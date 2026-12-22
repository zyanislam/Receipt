import type { Env, Role, Row } from "./types.ts";
import { escape } from "./html.ts";
import { sendWithGmail } from "./smtp.ts";

export interface Mail {
  to: string;
  toName: string;
  subject: string;
  text: string;
  html: string;
}

export type MailKind = "ask" | "remind" | "check" | "remindCheck" | "notYet" | "confirmed";

/** Who each email goes to. */
export const recipient: Record<MailKind, Role> = {
  ask: "payer", remind: "payer", notYet: "payer", confirmed: "payer", check: "receiver", remindCheck: "receiver",
};

/**
 * Written like a note between friends, because that's what it is and because spam filters distrust the
 * opposite: big buttons over hidden links, shouting subjects and heavy layouts. The link is always visible.
 */
export function compose(kind: MailKind, row: Row, link: string): Mail {
  const { payerName, receiverName, amountText, hangoutTitle, ownerName } = row;
  const words: Record<MailKind, { subject: string; body: string; ask: string }> = {
    ask: {
      subject: `Your share of ${hangoutTitle}`,
      body: `Your share of ${hangoutTitle} comes to ${amountText}, to ${receiverName}.`,
      ask: "When you've paid, mark it here:",
    },
    remind: {
      subject: `Your share of ${hangoutTitle}`,
      body: `A reminder that ${amountText} to ${receiverName} for ${hangoutTitle} is still open.`,
      ask: "If you've already paid, mark it here:",
    },
    check: {
      subject: `${payerName} paid you for ${hangoutTitle}`,
      body: `${payerName} says they've paid you ${amountText} for ${hangoutTitle}.`,
      ask: "Did it arrive? Answer here:",
    },
    remindCheck: {
      subject: `${payerName} paid you for ${hangoutTitle}`,
      body: `${payerName} says they've paid you ${amountText} for ${hangoutTitle}, and is waiting to hear if it arrived.`,
      ask: "You can answer here:",
    },
    notYet: {
      subject: `${hangoutTitle}: payment not there yet`,
      body: `${receiverName} hasn't got your ${amountText} for ${hangoutTitle} yet. Could you check it went through?`,
      ask: "Once it has, mark it here:",
    },
    confirmed: {
      subject: `${receiverName} got your payment for ${hangoutTitle}`,
      body: `${receiverName} got your ${amountText} for ${hangoutTitle}. You're all square.`,
      ask: "The details are here:",
    },
  };
  const role = recipient[kind];
  const name = role === "payer" ? payerName : receiverName;
  const { subject, body, ask } = words[kind];
  const how = role === "payer" && kind !== "confirmed" && row.instructions ? `How to pay: ${row.instructions}` : null;
  const footer = `Sent for ${ownerName} with Receipt, an app for splitting costs with friends. You can stop these emails at the same link.`;

  const paragraphs = [`Hi ${name},`, body, how].filter((p) => p !== null);
  const text = [...paragraphs, `${ask}\n${link}`, footer].join("\n\n");
  const html = `<!doctype html><html lang="en"><body>
${paragraphs.map((p) => `<p>${escape(p).replace(/\n/g, "<br>")}</p>`).join("\n")}
<p>${escape(ask)}<br><a href="${escape(link)}">${escape(link)}</a></p>
<p><small>${escape(footer)}</small></p>
</body></html>`;
  return { to: role === "payer" ? row.payerEmail! : row.receiverEmail!, toName: name, subject, text, html };
}

/** Sends with whichever provider the key belongs to. Throws if it wasn't accepted. */
export async function send(env: Env, mail: Mail, fromName: string, replyTo: string | null): Promise<void> {
  // Gmail app passwords are 16 letters, shown in groups of four.
  const password = env.MAIL_KEY.replace(/\s/g, "");
  const resend = env.MAIL_KEY.startsWith("re_");
  // The owner's own name: it's their address, and a name that doesn't fit it looks like a fake.
  const senderName = fromName.replace(/["<>\\]/g, "").trim() || "Receipt";
  if (replyTo === env.MAIL_FROM.toLowerCase()) replyTo = null;
  if (/^[a-z]{16}$/i.test(password)) {
    return sendWithGmail(env.MAIL_FROM, password, mail, senderName, replyTo, env.MAIL_URL);
  }
  const [url, headers, body] = resend
    ? ["https://api.resend.com/emails", { authorization: `Bearer ${env.MAIL_KEY}` }, {
        from: `"${senderName}" <${env.MAIL_FROM}>`, to: [mail.to], subject: mail.subject, text: mail.text, html: mail.html,
        ...(replyTo ? { reply_to: replyTo } : {}),
      }] as const
    : ["https://api.brevo.com/v3/smtp/email", { "api-key": env.MAIL_KEY }, {
        sender: { name: senderName, email: env.MAIL_FROM }, to: [{ email: mail.to, name: mail.toName }],
        subject: mail.subject, textContent: mail.text, htmlContent: mail.html,
        ...(replyTo ? { replyTo: { email: replyTo } } : {}),
      }] as const;
  const response = await fetch(env.MAIL_URL ?? url, {
    method: "POST",
    headers: { ...headers, "content-type": "application/json", accept: "application/json" },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(15_000),
  });
  await response.body?.cancel();
  // The status only: the provider's answer can repeat addresses.
  if (!response.ok) throw new Error(`Email provider answered ${response.status}`);
}
