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

export function compose(kind: MailKind, row: Row, link: string): Mail {
  const { payerName, receiverName, amountText, hangoutTitle, ownerName } = row;
  const words: Record<MailKind, { subject: string; body: string; button: string }> = {
    ask: {
      subject: `${amountText} to ${receiverName} for ${hangoutTitle}`,
      body: `Your share of ${hangoutTitle} is ready. You owe ${receiverName} ${amountText}.`,
      button: "View and mark as paid",
    },
    remind: {
      subject: `Reminder: ${amountText} to ${receiverName} for ${hangoutTitle}`,
      body: `You still owe ${receiverName} ${amountText} for ${hangoutTitle}. Already paid? Mark it as paid.`,
      button: "View and mark as paid",
    },
    check: {
      subject: `Did you get ${amountText} from ${payerName}?`,
      body: `${payerName} says they paid you ${amountText} for ${hangoutTitle}.`,
      button: "Check and confirm",
    },
    remindCheck: {
      subject: `Reminder: did you get ${amountText} from ${payerName}?`,
      body: `${payerName} says they paid you ${amountText} for ${hangoutTitle}, and is waiting for you to confirm.`,
      button: "Check and confirm",
    },
    notYet: {
      subject: `${receiverName} hasn't got your ${amountText} yet`,
      body: `${receiverName} says your ${amountText} for ${hangoutTitle} hasn't arrived. Check it went through, then mark it as paid again.`,
      button: "View and mark as paid",
    },
    confirmed: {
      subject: `${receiverName} got your ${amountText}`,
      body: `Your ${amountText} to ${receiverName} for ${hangoutTitle} is confirmed. Nothing left to do.`,
      button: "See the receipt",
    },
  };
  const role = recipient[kind];
  const name = role === "payer" ? payerName : receiverName;
  const { subject, body, button } = words[kind];
  const how = role === "payer" && kind !== "confirmed" && row.instructions ? row.instructions : null;
  const footer = `Sent for ${ownerName} by Receipt, an app for splitting costs with friends. You can stop these emails from the link above.`;

  const text = [`Hi ${name},`, body, how && `How to pay: ${how}`, `${button}: ${link}`, footer].filter(Boolean).join("\n\n");
  const html = `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width"></head>
<body style="margin:0;padding:24px 12px;background:#f1f1ee;font-family:ui-monospace,Menlo,Consolas,monospace;color:#111">
<table role="presentation" align="center" width="100%" style="max-width:440px;background:#fff;border-collapse:collapse"><tr><td style="padding:28px 24px">
<p style="margin:0 0 16px;font-size:15px;line-height:1.5">Hi ${escape(name)},</p>
<p style="margin:0 0 20px;font-size:15px;line-height:1.5">${escape(body)}</p>
<p style="margin:0 0 20px;padding:14px 0;border-top:1px dashed #999;border-bottom:1px dashed #999;font-size:26px;font-weight:700">${escape(amountText)}</p>
${how ? `<p style="margin:0 0 20px;font-size:14px;line-height:1.5"><b>How to pay</b><br>${escape(how).replace(/\n/g, "<br>")}</p>` : ""}
<p style="margin:0 0 24px"><a href="${escape(link)}" style="display:block;background:#111;color:#fff;text-align:center;text-decoration:none;padding:14px;font-size:15px;font-weight:700">${escape(button)}</a></p>
<p style="margin:0;font-size:12px;line-height:1.5;color:#666">${escape(footer)}</p>
</td></tr></table></body></html>`;
  return { to: role === "payer" ? row.payerEmail! : row.receiverEmail!, toName: name, subject, text, html };
}

/** Sends with whichever provider the key belongs to. Throws if it wasn't accepted. */
export async function send(env: Env, mail: Mail, fromName: string, replyTo: string | null): Promise<void> {
  // Gmail app passwords are 16 letters, shown in groups of four.
  const password = env.MAIL_KEY.replace(/\s/g, "");
  const resend = env.MAIL_KEY.startsWith("re_");
  const senderName = `${fromName.replace(/["<>\\]/g, "")} via Receipt`;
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
