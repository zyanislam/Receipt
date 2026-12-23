// Runs the real service locally (wrangler dev) with a fake email provider.
import assert from "node:assert/strict";
import { createHmac, randomUUID } from "node:crypto";
import { createServer } from "node:http";
import { after, before, beforeEach, test } from "node:test";
import { startService } from "./start.js";

const KEY = "test-app-key";
let base, service, provider;
let mails = [];
let providerStatus = 201;

before(async () => {
  provider = createServer((req, res) => {
    let body = "";
    req.on("data", (c) => (body += c)).on("end", () => {
      if (providerStatus < 300) mails.push({ headers: req.headers, ...JSON.parse(body) });
      res.writeHead(providerStatus).end("{}");
    });
  });
  await new Promise((r) => provider.listen(0, "127.0.0.1", r));
  service = await startService({
    APP_KEY: KEY, MAIL_KEY: "xkeysib-test", MAIL_FROM: "sender@example.com", REMIND_AFTER_DAYS: "0", MAX_REMINDERS: "2",
    MAIL_URL: `http://127.0.0.1:${provider.address().port}/`,
  });
  base = service.base;
}, { timeout: 60_000 });

after(() => {
  service?.stop();
  provider?.close();
});

beforeEach(async () => {
  providerStatus = 201;
  await api("DELETE", "");
  mails = [];
});

const api = (method, path, body, key = KEY) => fetch(`${base}/v1/requests${path}`, {
  method, headers: { authorization: `Bearer ${key}`, "content-type": "application/json" }, body: body && JSON.stringify(body),
});
const list = async () => (await (await api("GET", "")).json()).requests;
const stateOf = async (id) => (await list()).find((r) => r.id === id)?.state;
const linkIn = (mail) => mail.textContent.match(/http\S+\/p\/\S+/)[0];
const tap = (link, action) => fetch(link, { method: "POST", body: new URLSearchParams({ action }) });
const daily = () => fetch(`${base}/__scheduled?cron=*`);

const sample = (changes = {}) => ({
  hangoutID: randomUUID(), hangoutTitle: "Dinner", kind: "settlement", amountMinor: 40000, amountText: "৳400",
  payerID: randomUUID(), payerName: "Rafi", payerEmail: `rafi-${randomUUID()}@example.com`,
  receiverID: randomUUID(), receiverName: "Sam", receiverEmail: `sam-${randomUUID()}@example.com`,
  ownerName: "Alex", replyTo: "alex@example.com", instructions: "bKash 0123", claimed: false, ...changes,
});
async function ask(changes) {
  const id = randomUUID(), request = sample(changes);
  const response = await api("PUT", `/${id}`, request);
  assert.equal(response.status, 200, await response.clone().text());
  return { id, request };
}

test("the whole way: ask, paid, received, recorded", async () => {
  const { id, request } = await ask();
  assert.equal(mails.length, 1);
  assert.equal(mails[0].to[0].email, request.payerEmail);
  assert.equal(mails[0].headers["api-key"], "xkeysib-test");
  assert.equal(mails[0].replyTo.email, "alex@example.com");
  assert.match(mails[0].textContent, /You owe Sam ৳400/);
  assert.match(mails[0].textContent, /bKash 0123/);

  const payerLink = linkIn(mails[0]);
  const before = await (await fetch(payerLink)).text();
  assert.match(before, /I&#39;ve paid/);
  assert.equal(await stateOf(id), "open", "opening the link changes nothing");

  assert.match(await (await tap(payerLink, "paid")).text(), /Waiting for Sam/);
  assert.equal(await stateOf(id), "claimed");
  assert.equal(mails[1].to[0].email, request.receiverEmail);

  const receiverLink = linkIn(mails[1]);
  assert.notEqual(receiverLink, payerLink);
  assert.match(await (await tap(receiverLink, "received")).text(), /All square/);
  assert.equal(await stateOf(id), "confirmed");
  assert.equal(mails[2].to[0].email, request.payerEmail);

  assert.equal((await api("POST", `/${id}/recorded`)).status, 200);
  assert.equal(await stateOf(id), undefined);
  assert.match(await (await fetch(payerLink)).text(), /All square/);
});

test("the receiver can say it hasn't arrived, and the payer hears", async () => {
  const { id, request } = await ask();
  await tap(linkIn(mails[0]), "paid");
  await tap(linkIn(mails[1]), "missing");
  assert.equal(await stateOf(id), "open");
  assert.equal(mails[2].to[0].email, request.payerEmail);
  assert.match(mails[2].subject, /not there yet/);
});

test("the payer can't confirm for the receiver", async () => {
  const { id } = await ask();
  const payerLink = linkIn(mails[0]);
  await tap(payerLink, "received");
  assert.equal(await stateOf(id), "open");
  await tap(payerLink, "paid");
  await tap(payerLink, "received");
  assert.equal(await stateOf(id), "claimed");
  assert.equal((await fetch(payerLink.replace("/payer/", "/receiver/"))).status, 404);
});

test("wrong links and wrong keys are refused", async () => {
  const { id } = await ask();
  assert.equal((await tap(`${base}/p/${id}/payer/${"0".repeat(64)}`, "paid")).status, 404);
  assert.equal(await stateOf(id), "open");
  for (const [method, path] of [["GET", ""], ["DELETE", ""], ["PUT", `/${randomUUID()}`], ["POST", `/${id}/confirm`]]) {
    assert.equal((await api(method, path, method === "PUT" ? sample() : undefined, "wrong")).status, 401);
  }
  assert.equal((await fetch(`${base}/v1/requests`)).status, 401);
});

test("the link is shown in full, and older long links still work", async () => {
  const { id } = await ask();
  const link = linkIn(mails[0]);
  assert.ok(mails[0].htmlContent.includes(`>${link}</a>`));
  const hmac = createHmac("sha256", KEY).update(`link:${id}:payer`).digest("hex");
  assert.ok(link.endsWith(`/${hmac.slice(0, 32)}`));
  assert.equal((await fetch(link.replace(hmac.slice(0, 32), hmac))).status, 200);
  assert.equal((await fetch(link.slice(0, -1))).status, 404);
});

test("every kind of email has the same design", async () => {
  const { id } = await ask();                                    // ask
  await api("POST", `/${id}/remind`);                            // reminder by hand
  await tap(linkIn(mails[0]), "paid");                           // check
  await api("POST", `/${id}/remind`);                            // reminder to confirm
  await tap(linkIn(mails[2]), "missing");                        // not yet
  await daily();                                                 // automatic reminder
  await api("POST", `/${id}/confirm`);                           // confirmed
  await ask();                                                   // asked again after an undo
  assert.equal(mails.length, 8);
  for (const mail of mails) {
    assert.match(mail.htmlContent, /<table role="presentation"/, mail.subject);
    assert.match(mail.htmlContent, /font-size:26px[^>]*>৳400</, mail.subject);
    assert.match(mail.htmlContent, /background:#111[^>]*>[^<]+<\/a>/, mail.subject);
    assert.ok(mail.htmlContent.includes(`>${linkIn(mail)}</a>`), mail.subject);
  }
  assert.match(mails[1].subject, /^Reminder: /);
  assert.match(mails[5].subject, /^Reminder: /);
});

test("double taps and retries send one email", async () => {
  const id = randomUUID(), request = sample();
  await Promise.all([api("PUT", `/${id}`, request), api("PUT", `/${id}`, request)]);
  assert.equal(mails.length, 1);
  const link = linkIn(mails[0]);
  await Promise.all([tap(link, "paid"), tap(link, "paid"), tap(link, "paid")]);
  assert.equal(mails.length, 2);
});

test("the owner says they paid: the receiver is asked straight away", async () => {
  const { id, request } = await ask({ claimed: true, payerEmail: null });
  assert.equal(await stateOf(id), "claimed");
  assert.equal(mails[0].to[0].email, request.receiverEmail);
});

test("the owner can say it again after a \"not yet\"", async () => {
  const { id, request } = await ask({ claimed: true });
  await tap(linkIn(mails[0]), "missing");
  assert.equal(await stateOf(id), "open");
  await api("POST", `/${id}/claim`);
  assert.equal(await stateOf(id), "claimed");
  assert.equal(mails.at(-1).to[0].email, request.receiverEmail);
});

test("nothing is kept when the email can't be sent", async () => {
  providerStatus = 401;
  const id = randomUUID();
  const response = await api("PUT", `/${id}`, sample());
  assert.equal(response.status, 502);
  assert.equal(await stateOf(id), undefined);
});

test("a claim is kept when its email fails, and sent by the daily run", async () => {
  const { id, request } = await ask();
  providerStatus = 500;
  await tap(linkIn(mails[0]), "paid");
  assert.equal(await stateOf(id), "claimed");
  assert.equal(mails.length, 1);
  providerStatus = 201;
  await daily();
  assert.equal(mails[1].to[0].email, request.receiverEmail);
});

test("reminders stop after the limit, and when closed", async () => {
  await ask();
  await daily(); await daily(); await daily(); await daily();
  assert.equal(mails.length, 3, "one ask and two reminders");
  const { id } = await ask();
  await api("POST", `/${id}/close`);
  const link = linkIn(mails[3]);
  await daily();
  assert.equal(mails.length, 4);
  assert.match(await (await tap(link, "paid")).text(), /Nothing to do here/);
});

test("closing doesn't lose a confirmed payment", async () => {
  const { id } = await ask();
  await api("POST", `/${id}/confirm`);
  await api("POST", `/${id}/close`);
  assert.equal(await stateOf(id), "confirmed");
});

test("someone can stop emails, and start them again", async () => {
  const { id, request } = await ask();
  const link = linkIn(mails[0]);
  assert.match(await (await tap(link, "stop")).text(), /won&#39;t|won't get any more/);
  assert.equal((await api("POST", `/${id}/remind`)).status, 409);
  assert.equal((await api("PUT", `/${randomUUID()}`, sample({ payerEmail: request.payerEmail }))).status, 409);
  await daily();
  assert.equal(mails.length, 1);
  await tap(link, "resume");
  assert.equal((await api("POST", `/${id}/remind`)).status, 200);
  assert.equal(mails.length, 2);
});

test("names can't inject HTML or email headers", async () => {
  await ask({ payerName: "<script>x</script>", hangoutTitle: "Dinner\r\nBcc: a@b.com", ownerName: 'A" <evil@example.com>' });
  assert.doesNotMatch(mails[0].htmlContent, /<script>/);
  assert.doesNotMatch(mails[0].subject, /[\r\n]/);
  assert.doesNotMatch(mails[0].sender.name, /[<>"]/);
  await tap(linkIn(mails[0]), "paid");
  const page = await fetch(linkIn(mails[1]));
  assert.doesNotMatch(await page.text(), /<script>/);
  assert.match(page.headers.get("content-security-policy"), /default-src 'none'/);
});

test("bad requests are refused", async () => {
  for (const bad of [{ payerEmail: "nope" }, { payerEmail: null }, { amountMinor: 0 }, { amountMinor: 1.5 }, { kind: "x" },
    { payerName: " " }, { payerEmail: "a@b.com, c@d.com" }, { claimed: true, receiverEmail: null }]) {
    assert.equal((await api("PUT", `/${randomUUID()}`, sample(bad))).status, 400, JSON.stringify(bad));
  }
  assert.equal(mails.length, 0);
});

test("the list has no names or addresses", async () => {
  const { request } = await ask();
  const text = JSON.stringify(await list());
  for (const secret of [request.payerEmail, request.receiverEmail, "Rafi", "Dinner"]) assert.ok(!text.includes(secret));
});

// Links the owner sends

const byLink = (changes) => ask({ payerEmail: null, byLink: true, ...changes });
const linkFor = async (id) => (await (await api("POST", `/${id}/link`)).json()).link;

test("a link works without any email", async () => {
  const { id } = await byLink({ receiverEmail: null });
  const link = await linkFor(id);
  assert.match(link, new RegExp(`/p/${id}/payer/[0-9a-f]{32}$`));
  assert.equal(await linkFor(id), link, "asking again gives the same link");
  const page = await (await fetch(link)).text();
  assert.match(page, /You owe Sam/);
  assert.doesNotMatch(page, /Stop emails/);
  await tap(link, "paid");
  assert.equal(await stateOf(id), "claimed");
  assert.match(await linkFor(id), /\/receiver\//, "now the receiver acts");
  await daily();
  assert.equal(mails.length, 0);
  await api("POST", `/${id}/confirm`);
  assert.equal((await api("POST", `/${id}/link`)).status, 410);
});

test("the receiver still gets their email when the payer had a link", async () => {
  const { id, request } = await byLink();
  assert.equal((await list()).find((r) => r.id === id).canMail, false);
  await tap(await linkFor(id), "paid");
  assert.deepEqual(mails.map((m) => m.to[0].email), [request.receiverEmail]);
  assert.equal((await list()).find((r) => r.id === id).canMail, true);
});

test("saying you paid can be sent as a link", async () => {
  const { id } = await ask({ claimed: true, receiverEmail: null, byLink: true });
  assert.equal(mails.length, 0);
  await tap(await linkFor(id), "received");
  assert.equal(await stateOf(id), "confirmed");
});

test("someone with a link can be emailed later", async () => {
  const { id } = await byLink();
  const link = await linkFor(id), email = `late-${randomUUID()}@example.com`;
  providerStatus = 500;
  assert.equal((await api("POST", `/${id}/remind`, { email })).status, 502);
  assert.equal((await list())[0].canMail, false, "not kept when it can't be sent");
  providerStatus = 201;
  assert.equal((await api("POST", `/${id}/remind`, { email: "nonsense" })).status, 400);
  assert.equal((await api("POST", `/${id}/remind`, { email })).status, 200);
  assert.equal(mails[0].to[0].email, email);
  assert.match(mails[0].subject, /^Your share/, "their first email isn't a reminder");
  assert.equal(linkIn(mails[0]), link, "the link they already have keeps working");
});

test("an emailed request has a link too, and links need the key", async () => {
  const { id } = await ask();
  assert.equal(await linkFor(id), linkIn(mails[0]));
  assert.equal((await api("POST", `/${id}/link`, undefined, "wrong")).status, 401);
  assert.equal((await api("POST", `/${randomUUID()}/link`)).status, 410);
});
