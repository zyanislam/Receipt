import type { NewRequest } from "./types.ts";

export class Invalid extends Error {}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const EMAIL = /^[^\s@<>"',;:()[\]\\]+@[^\s@<>"',;:()[\]\\]+\.[^\s@<>"',;:()[\]\\.]{2,}$/;

export const isUUID = (value: unknown): value is string => typeof value === "string" && UUID.test(value);

/** One line, no control characters: safe in a subject. */
function line(value: unknown, name: string, max: number): string {
  if (typeof value !== "string") throw new Invalid(name);
  const text = value.replace(/[\p{Cc}\u2028\u2029]+/gu, " ").trim();
  if (!text || text.length > max) throw new Invalid(name);
  return text;
}

function email(value: unknown, name: string): string | null {
  if (value === null || value === undefined || value === "") return null;
  if (typeof value !== "string" || value.length > 254 || !EMAIL.test(value.trim())) throw new Invalid(name);
  return value.trim().toLowerCase();
}

function id(value: unknown, name: string): string {
  if (!isUUID(value)) throw new Invalid(name);
  return value.toLowerCase();
}

/** The address in a reminder's body, if there is one. */
export const parseEmail = (body: unknown): string | null =>
  typeof body === "object" && body !== null ? email((body as Record<string, unknown>).email, "email") : null;

export function parseRequest(body: unknown): NewRequest {
  if (typeof body !== "object" || body === null) throw new Invalid("body");
  const b = body as Record<string, unknown>;
  if (b.kind !== "settlement" && b.kind !== "iou") throw new Invalid("kind");
  if (typeof b.amountMinor !== "number" || !Number.isSafeInteger(b.amountMinor) || b.amountMinor <= 0) throw new Invalid("amountMinor");
  const instructions = typeof b.instructions === "string" ? b.instructions.trim().slice(0, 500) : "";
  const request: NewRequest = {
    hangoutID: id(b.hangoutID, "hangoutID"),
    hangoutTitle: line(b.hangoutTitle, "hangoutTitle", 200),
    kind: b.kind,
    amountMinor: b.amountMinor,
    amountText: line(b.amountText, "amountText", 40),
    payerID: id(b.payerID, "payerID"),
    payerName: line(b.payerName, "payerName", 100),
    payerEmail: email(b.payerEmail, "payerEmail"),
    receiverID: id(b.receiverID, "receiverID"),
    receiverName: line(b.receiverName, "receiverName", 100),
    receiverEmail: email(b.receiverEmail, "receiverEmail"),
    ownerName: line(b.ownerName, "ownerName", 100),
    replyTo: email(b.replyTo, "replyTo"),
    instructions: instructions || null,
    claimed: b.claimed === true,
    byLink: b.byLink === true,
  };
  if (request.payerID === request.receiverID) throw new Invalid("receiverID");
  // Someone has to be told: the payer to pay, or the receiver to confirm.
  if (!request.byLink && !(request.claimed ? request.receiverEmail : request.payerEmail)) throw new Invalid(request.claimed ? "receiverEmail" : "payerEmail");
  return request;
}
