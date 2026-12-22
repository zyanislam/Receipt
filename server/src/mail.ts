import type { Env, Role, Row } from "./types.ts";
import { escape } from "./html.ts";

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
 * Every email looks the same: a receipt with the amount and one button. The full link is always shown
 * under the button, because mail that hides where a button goes looks like phishing.
 */
export function compose(kind: MailKind, row: Row, link: string): Mail {
  const { payerName, receiverName, amountText, hangoutTitle, ownerName } = row;
  const words: Record<MailKind, { subject: string; label: string; body: string; button: string }> = {
    ask: {
      subject: `Your share of ${hangoutTitle}`,
      label: "Your share",
      body: `Your share of ${hangoutTitle} is ready. You owe ${receiverName} ${amountText}.`,
      button: "View and mark as paid",
    },
    remind: {
      subject: `Reminder: your share of ${hangoutTitle}`,
      label: "Still open",
      body: `A reminder that you owe ${receiverName} ${amountText} for ${hangoutTitle}. If you've already paid, just mark it.`,
      button: "View and mark as paid",
    },
    check: {
      subject: `${payerName} paid you for ${hangoutTitle}`,
      label: "Did it arrive?",
      body: `${payerName} says they've paid you ${amountText} for ${hangoutTitle}.`,
      button: "Check and confirm",
    },
    remindCheck: {
      subject: `Reminder: ${payerName} paid you for ${hangoutTitle}`,
      label: "Did it arrive?",
      body: `${payerName} says they've paid you ${amountText} for ${hangoutTitle}, and is waiting for you to confirm.`,
      button: "Check and confirm",
    },
    notYet: {
      subject: `${hangoutTitle}: payment not there yet`,
      label: "Not there yet",
      body: `${receiverName} hasn't got your ${amountText} for ${hangoutTitle} yet. Could you check it went through, then mark it again?`,
      button: "View and mark as paid",
    },
    confirmed: {
      subject: `${receiverName} got your payment for ${hangoutTitle}`,
      label: "Paid",
      body: `${receiverName} got your ${amountText} for ${hangoutTitle}. You're all square.`,
      button: "See the receipt",
    },
  };
  const role = recipient[kind];
  const name = role === "payer" ? payerName : receiverName;
  const { subject, label, body, button } = words[kind];
  const how = role === "payer" && kind !== "confirmed" ? row.instructions : null;
  const footer = `Sent for ${ownerName} with Receipt, an app for splitting costs with friends. You can stop these emails at the same link.`;

  const text = [`Hi ${name},`, body, how && `How to pay: ${how}`, `${button}:\n${link}`, footer].filter(Boolean).join("\n\n");
  const p = "margin:0 0 20px;font-size:15px;line-height:1.5";
  const html = `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>${escape(subject)}</title></head>
<body style="margin:0;padding:24px 12px;background:#f1f1ee;font-family:ui-monospace,Menlo,Consolas,monospace;color:#111">
<table role="presentation" align="center" width="100%" style="max-width:440px;margin:0 auto;background:#fff;border-collapse:collapse"><tr><td style="padding:28px 24px">
<p style="${p}">Hi ${escape(name)},</p>
<p style="${p}">${escape(body)}</p>
<div style="margin:0 0 20px;padding:14px 0;border-top:1px dashed #999;border-bottom:1px dashed #999">
<div style="font-size:12px;color:#5e5e5e">${escape(label)}</div>
<div style="font-size:26px;font-weight:700;line-height:1.4">${escape(amountText)}</div>
</div>
${how ? `<p style="${p}"><b>How to pay</b><br>${escape(how).replace(/\n/g, "<br>")}</p>` : ""}
<p style="margin:0 0 12px"><a href="${escape(link)}" style="display:block;background:#111;color:#fff;text-align:center;text-decoration:none;padding:14px;font-size:15px;font-weight:700">${escape(button)}</a></p>
<p style="margin:0 0 24px;font-size:12px;line-height:1.5;word-break:break-all"><a href="${escape(link)}" style="color:#5e5e5e">${escape(link)}</a></p>
<p style="margin:0;font-size:12px;line-height:1.5;color:#5e5e5e">${escape(footer)}</p>
</td></tr></table></body></html>`;
  return { to: role === "payer" ? row.payerEmail! : row.receiverEmail!, toName: name, subject, text, html };
}

/** Sends with whichever provider the key belongs to. Throws if it wasn't accepted. */
export async function send(env: Env, mail: Mail, fromName: string, replyTo: string | null): Promise<void> {
  const resend = env.MAIL_KEY.startsWith("re_");
  const senderName = (env.MAIL_NAME || fromName).replace(/["<>\\]/g, "").trim() || "Receipt";
  if (replyTo === env.MAIL_FROM.toLowerCase()) replyTo = null;
  if (env.MAIL_KEY.startsWith("https://script.google.com/")) return sendWithScript(env, mail, senderName, replyTo);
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

/** Asks gmail-script.js, in the owner's Google account, to send it. The script can send mail but not read any. */
async function sendWithScript(env: Env, mail: Mail, name: string, replyTo: string | null): Promise<void> {
  const [url, secret] = env.MAIL_KEY.split("#");
  const { to, subject, text, html } = mail;
  const response = await fetch(env.MAIL_URL ?? url!, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ secret, to, subject, text, html, name, replyTo }),
    signal: AbortSignal.timeout(20_000),
  });
  // Google answers 200 with a web page when the script is missing or broken, so only a clear yes counts.
  const answer = await response.json<{ ok?: boolean; error?: string }>().catch(() => null);
  if (answer?.ok !== true) throw new Error(`Gmail script: ${answer?.error ?? `no answer (${response.status})`}`);
}
