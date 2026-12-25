import { message, requestPage } from "./html.ts";
import { billPage } from "./bill.ts";
import { LINK_LENGTH, same, signature } from "./links.ts";
import type { Env, Role } from "./types.ts";
import { Invalid, isUUID, parseBill, parseEmail, parseRequest } from "./validate.ts";

export { Book } from "./book.ts";

const json = (body: unknown, status = 200) => Response.json(body, { status, headers: { "cache-control": "no-store" } });
const book = (env: Env) => env.BOOK.get(env.BOOK.idFromName("book"));

export default {
  async fetch(request, env): Promise<Response> {
    const url = new URL(request.url);
    try {
      if (url.pathname.startsWith("/v1/")) return await api(request, env, url);
      if (url.pathname.startsWith("/p/")) return await link(request, env, url);
      if (url.pathname.startsWith("/b/")) return await billLink(request, env, url);
    } catch (error) {
      if (error instanceof Invalid) return json({ error: "invalid", field: error.message }, 400);
      console.error("Request failed:", error instanceof Error ? error.message : "unknown");
      return /^\/[pb]\//.test(url.pathname)
        ? message("Something went wrong", "Nothing was changed. Try again in a minute.", 500)
        : json({ error: "server" }, 500);
    }
    return message("Receipt", "This address sends emails for the Receipt app.", url.pathname === "/" ? 200 : 404);
  },

  async scheduled(_event, env): Promise<void> {
    await book(env).daily();
  },
} satisfies ExportedHandler<Env>;

/** For the app only: needs APP_KEY. */
async function api(request: Request, env: Env, url: URL): Promise<Response> {
  const given = request.headers.get("authorization")?.replace(/^Bearer /, "") ?? "";
  if (!env.APP_KEY || !(await same(given, env.APP_KEY))) return json({ error: "unauthorized" }, 401);

  const [, , resource, rawID, action] = url.pathname.split("/");
  const route = `${request.method} ${resource}`;
  if (route === "GET requests" && !rawID) return json({ requests: await book(env).list(), bills: await book(env).listBills() });
  if (route === "DELETE requests" && !rawID) {
    await book(env).deleteEverything();
    return json({ ok: true });
  }
  if ((resource !== "requests" && resource !== "bills") || !isUUID(rawID)) return json({ error: "notFound" }, 404);
  const id = rawID.toLowerCase();

  if (resource === "bills") {
    if (request.method === "PUT" && !action) {
      return json({ link: await book(env).putBill(id, parseBill(await request.json().catch(() => null)), url.origin) });
    }
    if (request.method === "POST" && action === "close") {
      await book(env).closeBill(id);
      return json({ ok: true });
    }
    return json({ error: "notFound" }, 404);
  }

  const answer = (result: "ok" | "stopped" | "mailFailed") =>
    result === "ok" ? json({ ok: true }) : json({ error: result }, result === "stopped" ? 409 : 502);

  if (request.method === "PUT" && !action) {
    return answer(await book(env).create(id, parseRequest(await request.json().catch(() => null)), url.origin));
  }
  if (request.method === "POST") {
    switch (action) {
      case "claim": await book(env).claim(id); return json({ ok: true });
      case "remind": return answer(await book(env).remind(id, parseEmail(await request.json().catch(() => null))));
      case "link": {
        const page = await book(env).link(id);
        return page ? json({ link: page }) : json({ error: "finished" }, 410);
      }
      case "confirm": await book(env).confirm(id); return json({ ok: true });
      case "reject": await book(env).reject(id); return json({ ok: true });
      case "recorded": await book(env).recorded(id); return json({ ok: true });
      case "close": await book(env).close(id); return json({ ok: true });
    }
  }
  return json({ error: "notFound" }, 404);
}

const gone = () => message("This link doesn't work", "It may be old. Ask whoever sent it for a new one.", 404);

/** For friends: the one link everybody on a bill gets. */
async function billLink(request: Request, env: Env, url: URL): Promise<Response> {
  const [, , id, given] = url.pathname.split("/");
  if (!isUUID(id) || !given || !env.APP_KEY) return gone();
  if (!(await same(given, (await signature(env.APP_KEY, id, "bill")).slice(0, LINK_LENGTH)))) return gone();

  if (request.method === "POST") {
    const form = await request.formData();
    const who = form.get("who");
    if (isUUID(who)) await book(env).answerBill(id, who, form.getAll("line").filter((l) => typeof l === "string"));
    // Back to the page, so reloading doesn't post again.
    const back = isUUID(who) ? `${url.pathname}?who=${who}` : url.pathname;
    return new Response(null, { status: 303, headers: { location: back, "cache-control": "no-store" } });
  }
  if (request.method !== "GET" && request.method !== "HEAD") return new Response(null, { status: 405 });
  const bill = await book(env).getBill(id);
  if (!bill) return gone();
  if (bill === "closed") return message("All done", "Everyone's part of this bill has been worked out. Nothing left to pick.");
  return billPage(bill, url.pathname, url.searchParams.get("who"), url.searchParams.has("change"));
}

/** For friends: the signed link they were sent. */
async function link(request: Request, env: Env, url: URL): Promise<Response> {
  const [, , id, role, given] = url.pathname.split("/");
  if (!isUUID(id) || (role !== "payer" && role !== "receiver") || !given) return gone();
  if (!env.APP_KEY) return gone();
  const full = await signature(env.APP_KEY, id, role as Role);
  // The first emails had the whole signature in their links.
  if (!(await same(given, full.slice(0, LINK_LENGTH))) && !(await same(given, full))) return gone();

  if (request.method === "POST") {
    const action = (await request.formData()).get("action");
    if (action === "paid" && role === "payer") await book(env).claim(id);
    else if (action === "received" && role === "receiver") await book(env).confirm(id);
    else if (action === "missing" && role === "receiver") await book(env).reject(id);
    else if (action === "stop") await book(env).stop(id, role);
    else if (action === "resume") await book(env).resume(id, role);
    // Back to the page, so reloading doesn't post again.
    return new Response(null, { status: 303, headers: { location: url.pathname, "cache-control": "no-store" } });
  }
  if (request.method !== "GET" && request.method !== "HEAD") return new Response(null, { status: 405 });
  const row = await book(env).get(id);
  return row ? requestPage(row, role, await book(env).isStoppedFor(id, role)) : gone();
}
