import type { Role } from "./types.ts";

/** One page for the whole group, instead of one per person. */
export type Page = Role | "bill";

const encoder = new TextEncoder();

/** The part of a link that proves it came from the owner. It can't be guessed or made without APP_KEY. */
export async function signature(key: string, id: string, page: Page): Promise<string> {
  const hmacKey = await crypto.subtle.importKey("raw", encoder.encode(key), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const bytes = new Uint8Array(await crypto.subtle.sign("HMAC", hmacKey, encoder.encode(`link:${id}:${page}`)));
  return [...bytes].map((b) => b.toString(16).padStart(2, "0")).join("");
}

/** What goes in the link: 128 bits is plenty, and shorter links look less like spam. */
export const LINK_LENGTH = 32;

/** Compares without giving away how much matched. */
export async function same(a: string, b: string): Promise<boolean> {
  const [x, y] = await Promise.all([a, b].map((s) => crypto.subtle.digest("SHA-256", encoder.encode(s))));
  const xs = new Uint8Array(x!), ys = new Uint8Array(y!);
  let difference = 0;
  for (let i = 0; i < xs.length; i++) difference |= xs[i]! ^ ys[i]!;
  return difference === 0;
}
