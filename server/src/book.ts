import { DurableObject } from "cloudflare:workers";
import { LINK_LENGTH, signature } from "./links.ts";
import { compose, recipient, send, type MailKind } from "./mail.ts";
import type { Bill, Env, NewBill, NewRequest, Role, Row, State } from "./types.ts";

const DAY = 86_400_000;
/** However often two people go back and forth, one request never sends more than this. */
const MAX_MAILS = 20;

export type CreateResult = "ok" | "stopped" | "mailFailed";

/** Who has to act next: the payer to pay, or the receiver to confirm. */
const actor = (row: Row): Role => (row.state === "open" ? "payer" : "receiver");

/** Every request, in one place. One owner, so one object; its storage makes each change atomic. */
export class Book extends DurableObject<Env> {
  private sql = this.ctx.storage.sql;

  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    this.sql.exec(`
      CREATE TABLE IF NOT EXISTS requests (
        id TEXT PRIMARY KEY, hangoutID TEXT NOT NULL, hangoutTitle TEXT NOT NULL, kind TEXT NOT NULL,
        amountMinor INTEGER NOT NULL, amountText TEXT NOT NULL,
        payerID TEXT NOT NULL, payerName TEXT NOT NULL, payerEmail TEXT,
        receiverID TEXT NOT NULL, receiverName TEXT NOT NULL, receiverEmail TEXT,
        ownerName TEXT NOT NULL, replyTo TEXT, instructions TEXT,
        state TEXT NOT NULL, createdAt INTEGER NOT NULL, updatedAt INTEGER NOT NULL,
        mailedAt INTEGER, reminders INTEGER NOT NULL DEFAULT 0, mails INTEGER NOT NULL DEFAULT 0
      );
      CREATE TABLE IF NOT EXISTS stopped (email TEXT PRIMARY KEY);
      CREATE TABLE IF NOT EXISTS bills (id TEXT PRIMARY KEY, content TEXT, updatedAt INTEGER NOT NULL);
      CREATE TABLE IF NOT EXISTS answers (
        bill TEXT NOT NULL, person TEXT NOT NULL, lines TEXT NOT NULL, at INTEGER NOT NULL, PRIMARY KEY (bill, person)
      );
    `);
  }

  get(id: string): Row | null {
    return this.sql.exec<Row>("SELECT * FROM requests WHERE id = ?", id).toArray()[0] ?? null;
  }

  /** What the app still needs to know about. Ids and states only: the app has the names. */
  list() {
    return this.sql
      .exec<Row>("SELECT * FROM requests WHERE state IN ('open', 'claimed', 'confirmed') ORDER BY createdAt, id")
      .toArray()
      .map((r) => ({
        id: r.id, hangoutID: r.hangoutID, kind: r.kind, amountMinor: r.amountMinor, payerID: r.payerID,
        receiverID: r.receiverID, state: r.state, createdAt: r.createdAt, updatedAt: r.updatedAt, mailedAt: r.mailedAt,
        canMail: !!this.address(r, actor(r)),
      }));
  }

  /** Saves a request and emails whoever acts next, unless the owner sends the link. Asking twice with one id sends one email. */
  async create(id: string, r: NewRequest, origin: string): Promise<CreateResult> {
    if (this.get(id)) return "ok";
    if (!r.byLink && this.isStopped(r.claimed ? r.receiverEmail : r.payerEmail)) return "stopped";
    const now = Date.now();
    this.sql.exec(
      `INSERT INTO requests (id, hangoutID, hangoutTitle, kind, amountMinor, amountText, payerID, payerName, payerEmail,
        receiverID, receiverName, receiverEmail, ownerName, replyTo, instructions, state, createdAt, updatedAt)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      id, r.hangoutID, r.hangoutTitle, r.kind, r.amountMinor, r.amountText, r.payerID, r.payerName, r.payerEmail,
      r.receiverID, r.receiverName, r.receiverEmail, r.ownerName, r.replyTo, r.instructions,
      r.claimed ? "claimed" : "open", now, now,
    );
    this.ctx.storage.kv.put("origin", origin);
    if (r.byLink || (await this.mail(id, r.claimed ? "check" : "ask"))) return "ok";
    this.sql.exec("DELETE FROM requests WHERE id = ?", id);
    return "mailFailed";
  }

  /** The payer says they've paid. */
  async claim(id: string): Promise<void> {
    if (this.move(id, ["open"], "claimed")) await this.mail(id, "check");
  }

  /** The receiver (or the owner, in the app) has the money. */
  async confirm(id: string): Promise<void> {
    if (this.move(id, ["open", "claimed"], "confirmed")) await this.mail(id, "confirmed");
  }

  /** The receiver doesn't have it: back to the payer. */
  async reject(id: string): Promise<void> {
    if (this.move(id, ["claimed"], "open")) await this.mail(id, "notYet");
  }

  /** The app recorded the confirmed payment. */
  recorded(id: string): void {
    this.move(id, ["confirmed"], "done");
  }

  /** Paid another way, or no longer owed. Never closes a confirmed payment the app hasn't recorded. */
  close(id: string): void {
    this.move(id, ["open", "claimed"], "closed");
  }

  /** The page of whoever acts next, for the owner to send. Null when there's nothing left to do. */
  async link(id: string): Promise<string | null> {
    const row = this.get(id);
    return row && (row.state === "open" || row.state === "claimed") ? this.pageLink(id, actor(row)) : null;
  }

  /** The owner asks again by hand. `email` is used if this person only had a link until now. */
  async remind(id: string, email: string | null): Promise<CreateResult> {
    const row = this.get(id);
    if (!row || (row.state !== "open" && row.state !== "claimed")) return "ok";
    const role = actor(row);
    const known = this.address(row, role);
    if (this.isStopped(known ?? email)) return "stopped";
    if (!known) this.setAddress(id, role, email);
    const isFirst = row.mails === 0;
    const kind = row.state === "open" ? (isFirst ? "ask" : "remind") : isFirst ? "check" : "remindCheck";
    if (await this.mail(id, kind)) return "ok";
    // Not sent, so they stay without emails rather than getting one tomorrow.
    if (!known) this.setAddress(id, role, null);
    return "mailFailed";
  }

  stop(id: string, role: Role): void {
    const row = this.get(id);
    const email = row && this.address(row, role);
    if (email) this.sql.exec("INSERT OR IGNORE INTO stopped (email) VALUES (?)", email);
  }

  resume(id: string, role: Role): void {
    const row = this.get(id);
    const email = row && this.address(row, role);
    if (email) this.sql.exec("DELETE FROM stopped WHERE email = ?", email);
  }

  isStoppedFor(id: string, role: Role): boolean {
    const row = this.get(id);
    return !!row && this.isStopped(this.address(row, role));
  }

  /** Once a day: remind whoever has to act, and delete what's finished. */
  async daily(): Promise<void> {
    const now = Date.now();
    this.sql.exec("DELETE FROM requests WHERE state IN ('done', 'closed') AND updatedAt < ?", now - 30 * DAY);
    this.sql.exec("DELETE FROM requests WHERE updatedAt < ?", now - 90 * DAY);
    this.sql.exec("DELETE FROM bills WHERE updatedAt < ?", now - 30 * DAY);
    this.sql.exec("DELETE FROM answers WHERE bill NOT IN (SELECT id FROM bills)");
    const due = this.sql
      .exec<Row>(
        `SELECT * FROM requests WHERE state IN ('open', 'claimed') AND reminders < ? AND (mailedAt IS NULL OR mailedAt <= ?)`,
        Number(this.env.MAX_REMINDERS), now - Number(this.env.REMIND_AFTER_DAYS) * DAY,
      )
      .toArray();
    for (const row of due) {
      const sent = await this.mail(row.id, row.state === "open" ? "remind" : "remindCheck");
      if (sent) this.sql.exec("UPDATE requests SET reminders = reminders + 1 WHERE id = ? AND state = ?", row.id, row.state);
    }
  }

  /** Forgets every request and bill. People who stopped emails stay stopped. */
  deleteEverything(): void {
    this.sql.exec("DELETE FROM requests");
    this.sql.exec("DELETE FROM bills");
    this.sql.exec("DELETE FROM answers");
  }

  // Bills friends say what they had on

  /** Puts a bill's page online, or brings it up to date: whoever answered already has. */
  async putBill(id: string, bill: NewBill, origin: string): Promise<string> {
    this.sql.exec(
      `INSERT INTO bills (id, content, updatedAt) VALUES (?, ?, ?)
       ON CONFLICT (id) DO UPDATE SET content = excluded.content, updatedAt = excluded.updatedAt`,
      id, JSON.stringify(bill), Date.now(),
    );
    // Someone taken off the bill.
    for (const { person } of this.answers(id)) {
      if (!bill.people.some((p) => p.id === person)) this.sql.exec("DELETE FROM answers WHERE bill = ? AND person = ?", id, person);
    }
    this.ctx.storage.kv.put("origin", origin);
    return `${origin}/b/${id}/${(await signature(this.env.APP_KEY, id, "bill")).slice(0, LINK_LENGTH)}`;
  }

  /** "closed" once the owner has used the answers. Null if it was never here, or is long gone. */
  getBill(id: string): Bill | "closed" | null {
    const row = this.sql.exec<{ content: string | null }>("SELECT content FROM bills WHERE id = ?", id).toArray()[0];
    if (!row) return null;
    if (row.content === null) return "closed";
    const bill = JSON.parse(row.content) as NewBill;
    const known = new Set(bill.lines.map((l) => l.id));
    // Items that changed since are asked about again.
    return { id, ...bill, answers: this.answers(id).map((a) => ({ ...a, lines: a.lines.filter((l) => known.has(l)) })) };
  }

  /** For the app: ids only, it has the names. */
  listBills() {
    return this.sql
      .exec<{ id: string }>("SELECT id FROM bills WHERE content IS NOT NULL ORDER BY id")
      .toArray()
      .map(({ id }) => this.getBill(id) as Bill)
      .map((b) => ({ id: b.id, people: b.people.filter((p) => !p.isOwner).map((p) => p.id), lines: b.lines.map((l) => l.id), answers: b.answers }));
  }

  /** What one person had. Replaces only their own earlier answer, so two people at once both count. */
  answerBill(id: string, person: string, lines: string[]): void {
    const bill = this.getBill(id);
    if (!bill || bill === "closed" || !bill.people.some((p) => p.id === person && !p.isOwner)) return;
    const picked = bill.lines.map((l) => l.id).filter((l) => lines.includes(l));
    const now = Date.now();
    this.sql.exec("INSERT OR REPLACE INTO answers (bill, person, lines, at) VALUES (?, ?, ?, ?)", id, person, JSON.stringify(picked), now);
    this.sql.exec("UPDATE bills SET updatedAt = ? WHERE id = ?", now, id);
  }

  /** Forgets everything on it straight away. Only its id stays a while, so the link can say it's done. */
  closeBill(id: string): void {
    this.sql.exec("DELETE FROM answers WHERE bill = ?", id);
    this.sql.exec("UPDATE bills SET content = NULL, updatedAt = ? WHERE id = ?", Date.now(), id);
  }

  private answers(bill: string): Bill["answers"] {
    return this.sql
      .exec<{ person: string; lines: string; at: number }>("SELECT person, lines, at FROM answers WHERE bill = ? ORDER BY at, person", bill)
      .toArray()
      .map((a) => ({ person: a.person, lines: JSON.parse(a.lines) as string[], at: a.at }));
  }

  // Helpers

  /** Changes state if it's in one of `from`. False means someone got there first, so nothing is sent twice. */
  private move(id: string, from: State[], to: State): boolean {
    const marks = from.map(() => "?").join(", ");
    return this.sql.exec(
      `UPDATE requests SET state = ?, updatedAt = ?, mailedAt = NULL, reminders = 0 WHERE id = ? AND state IN (${marks})`,
      to, Date.now(), id, ...from,
    ).rowsWritten > 0;
  }

  private setAddress(id: string, role: Role, email: string | null): void {
    this.sql.exec(`UPDATE requests SET ${role === "payer" ? "payerEmail" : "receiverEmail"} = ? WHERE id = ?`, email, id);
  }

  private async pageLink(id: string, role: Role): Promise<string> {
    const origin = this.ctx.storage.kv.get<string>("origin");
    return `${origin}/p/${id}/${role}/${(await signature(this.env.APP_KEY, id, role)).slice(0, LINK_LENGTH)}`;
  }

  private address(row: Row, role: Role): string | null {
    return role === "payer" ? row.payerEmail : row.receiverEmail;
  }

  private isStopped(email: string | null): boolean {
    return !!email && this.sql.exec("SELECT 1 FROM stopped WHERE email = ?", email).toArray().length > 0;
  }

  /** False if it couldn't be sent. The daily run tries again, since `mailedAt` stays empty. */
  private async mail(id: string, kind: MailKind): Promise<boolean> {
    const row = this.get(id);
    if (!row) return false;
    const role = recipient[kind];
    const to = this.address(row, role);
    if (!to || this.isStopped(to) || row.mails >= MAX_MAILS) return false;
    const link = await this.pageLink(id, role);
    try {
      await send(this.env, compose(kind, row, link), row.ownerName, row.replyTo);
    } catch (error) {
      console.error("Email not sent:", error instanceof Error ? error.message : "unknown");
      return false;
    }
    this.sql.exec("UPDATE requests SET mails = mails + 1 WHERE id = ?", id);
    this.sql.exec("UPDATE requests SET mailedAt = ? WHERE id = ? AND state = ?", Date.now(), id, row.state);
    return true;
  }
}
