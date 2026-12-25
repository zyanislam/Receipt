import type { NewBill, NewRequest } from "./types.ts";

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

const LINE_ID = /^[0-9a-f]{8,64}$/;

function list(value: unknown, name: string, max: number): Record<string, unknown>[] {
  if (!Array.isArray(value) || value.length === 0 || value.length > max) throw new Invalid(name);
  if (value.some((v) => typeof v !== "object" || v === null)) throw new Invalid(name);
  return value;
}

const unique = (ids: string[], name: string): void => {
  if (new Set(ids).size !== ids.length) throw new Invalid(name);
};

export function parseBill(body: unknown): NewBill {
  if (typeof body !== "object" || body === null) throw new Invalid("body");
  const b = body as Record<string, unknown>;
  const people = list(b.people, "people", 100).map((p) => ({
    id: id(p.id, "people.id"), name: line(p.name, "people.name", 100), isOwner: p.isOwner === true,
  }));
  unique(people.map((p) => p.id), "people.id");
  if (people.every((p) => p.isOwner)) throw new Invalid("people");
  const lines = list(b.lines, "lines", 300).map((l) => {
    if (typeof l.id !== "string" || !LINE_ID.test(l.id)) throw new Invalid("lines.id");
    if (!Array.isArray(l.pickedBy)) throw new Invalid("lines.pickedBy");
    const pickedBy = l.pickedBy.map((p) => id(p, "lines.pickedBy"));
    if (pickedBy.some((p) => !people.some((known) => known.id === p))) throw new Invalid("lines.pickedBy");
    return { id: l.id, title: line(l.title, "lines.title", 200), priceText: line(l.priceText, "lines.priceText", 40), pickedBy };
  });
  unique(lines.map((l) => l.id), "lines.id");
  return { title: line(b.title, "title", 200), ownerName: line(b.ownerName, "ownerName", 100), people, lines };
}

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
