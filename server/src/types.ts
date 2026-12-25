export interface Env {
  BOOK: DurableObjectNamespace<import("./book.ts").Book>;
  /** Shared with the app. Also signs the links in emails. */
  APP_KEY: string;
  /** The Gmail script's address and secret ("https://script.google.com/…/exec#secret"), or a Resend ("re_…") or Brevo ("xkeysib-…") API key. */
  MAIL_KEY: string;
  /** The sender address: that Gmail account, or one verified with the email provider. */
  MAIL_FROM: string;
  /** The name on the sending account. Emails under another name than its usual one may look like a fake. */
  MAIL_NAME?: string;
  REMIND_AFTER_DAYS: string;
  MAX_REMINDERS: string;
  /** Tests only: where to post emails instead of the real provider. */
  MAIL_URL?: string;
}

export type Role = "payer" | "receiver";

/**
 * open: to pay. claimed: the payer says they've paid. confirmed: the receiver has it, and the app
 * still has to record it. done: the app recorded it. closed: paid another way, or the amount changed.
 */
export type State = "open" | "claimed" | "confirmed" | "done" | "closed";

/** What the app sends to ask for one payment. */
export interface NewRequest {
  hangoutID: string;
  hangoutTitle: string;
  kind: "settlement" | "iou";
  amountMinor: number;
  /** Already formatted: "৳400". */
  amountText: string;
  payerID: string;
  payerName: string;
  payerEmail: string | null;
  receiverID: string;
  receiverName: string;
  receiverEmail: string | null;
  /** Whose app this is. */
  ownerName: string;
  replyTo: string | null;
  /** How to pay, when the owner is the receiver. */
  instructions: string | null;
  /** True when the payer already said they paid (the owner, in the app). */
  claimed: boolean;
  /** The owner sends the link themself: nobody is emailed now, and no address is needed. */
  byLink: boolean;
}

/** What the app sends so friends can say what they had. */
export interface NewBill {
  title: string;
  /** Whose app this is. */
  ownerName: string;
  /** Everyone sharing the bill. The owner picks in the app, so the page doesn't offer their name. */
  people: { id: string; name: string; isOwner: boolean }[];
  /** `id` is made by the app from what's printed, so it stays the same when the list is sent again. */
  lines: { id: string; title: string; priceText: string; /** Who the owner says had it. */ pickedBy: string[] }[];
}

/** An open bill, with what each person who answered had. */
export interface Bill extends NewBill {
  id: string;
  answers: { person: string; lines: string[]; at: number }[];
}

export interface Row extends Record<string, SqlStorageValue> {
  id: string;
  hangoutID: string;
  hangoutTitle: string;
  kind: string;
  amountMinor: number;
  amountText: string;
  payerID: string;
  payerName: string;
  payerEmail: string | null;
  receiverID: string;
  receiverName: string;
  receiverEmail: string | null;
  ownerName: string;
  replyTo: string | null;
  instructions: string | null;
  state: State;
  createdAt: number;
  updatedAt: number;
  /** Last email about the current state, to whoever has to act. */
  mailedAt: number | null;
  reminders: number;
  /** Every email ever sent for this request. */
  mails: number;
}
