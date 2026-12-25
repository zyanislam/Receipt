import type { Role, Row } from "./types.ts";

export const escape = (text: string): string =>
  text.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]!);

const STYLE = `
:root{color-scheme:light dark;--bg:#f1f1ee;--paper:#fff;--ink:#111;--soft:#5e5e5e;--line:#999}
@media (prefers-color-scheme:dark){:root{--bg:#0d0d0d;--paper:#1b1b1b;--ink:#f3f3f0;--soft:#a8a8a8;--line:#666}}
*{box-sizing:border-box}
body{margin:0;min-height:100vh;display:grid;place-items:center;padding:24px 16px;background:var(--bg);color:var(--ink);font:16px/1.5 ui-monospace,Menlo,Consolas,monospace}
main{width:100%;max-width:420px;background:var(--paper);padding:32px 24px}
h1{font-size:20px;line-height:1.35;margin:0 0 8px;overflow-wrap:anywhere}
p{margin:0 0 16px;color:var(--soft);overflow-wrap:anywhere}
.amount{margin:20px 0;padding:16px 0;border-block:1px dashed var(--line);font-size:32px;font-weight:700;color:var(--ink)}
.how{white-space:pre-line;color:var(--ink)}
form{margin:0 0 12px}
button{width:100%;min-height:50px;font:inherit;font-weight:700;border:2px solid var(--ink);background:var(--ink);color:var(--paper);cursor:pointer}
button.plain{background:none;color:var(--ink)}
button.link{border:0;background:none;color:var(--soft);font-weight:400;font-size:13px;text-decoration:underline;min-height:44px}
button:focus-visible,a:focus-visible,input:focus-visible{outline:3px solid #2747d9;outline-offset:3px}
.list{margin:20px 0;padding:0;border-block:1px dashed var(--line);list-style:none}
.name,label{display:flex;align-items:center;gap:12px;width:100%;min-height:52px;padding:10px 0;color:var(--ink);text-decoration:none;cursor:pointer}
.name{justify-content:space-between;font-weight:700}
.what{flex:1;min-width:0;overflow-wrap:anywhere}
small{display:block;font-size:13px;font-weight:400;color:var(--soft)}
input[type=checkbox]{flex:none;width:24px;height:24px;margin:0;accent-color:var(--ink)}
:checked+.what{font-weight:700}
a.link{display:inline-block;padding:12px 0;color:var(--soft);font-size:13px}`;

export function page(title: string, body: string, status = 200): Response {
  return new Response(
    `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex"><title>${escape(title)}</title><style>${STYLE}</style></head><body><main>${body}</main></body></html>`,
    {
      status,
      headers: {
        "content-type": "text/html; charset=utf-8",
        "cache-control": "no-store",
        "referrer-policy": "no-referrer",
        "x-content-type-options": "nosniff",
        "x-robots-tag": "noindex",
        "content-security-policy": "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'",
      },
    },
  );
}

export const message = (title: string, text: string, status = 200): Response =>
  page(title, `<h1>${escape(title)}</h1><p>${escape(text)}</p>`, status);

const button = (action: string, label: string, style = ""): string =>
  `<form method="post"><button class="${style}" name="action" value="${action}">${escape(label)}</button></form>`;

/** The page behind a friend's link. Buttons post, so mail scanners that open links change nothing. */
export function requestPage(row: Row, role: Role, stopped: boolean): Response {
  const { payerName, receiverName, hangoutTitle, amountText } = row;
  const amount = `<div class="amount">${escape(amountText)}</div>`;
  let title: string;
  let text: string;
  let actions = "";

  if (row.state === "closed") {
    return message("Nothing to do here", "This request was closed: it was settled another way, or the amount changed.");
  } else if (row.state === "confirmed" || row.state === "done") {
    title = "All square";
    text = role === "payer" ? `${receiverName} got your payment for ${hangoutTitle}.` : `You confirmed ${payerName}'s payment for ${hangoutTitle}.`;
  } else if (role === "payer" && row.state === "open") {
    title = `You owe ${receiverName}`;
    text = `For ${hangoutTitle}. Pay them the way you usually do, then tap the button.`;
    if (row.instructions) actions += `<p class="how">${escape(row.instructions)}</p>`;
    actions += button("paid", "I've paid");
  } else if (role === "payer") {
    title = `Waiting for ${receiverName}`;
    text = `You said you've paid for ${hangoutTitle}. It counts as paid once ${receiverName} confirms.`;
  } else if (row.state === "claimed") {
    title = `Did ${payerName} pay you?`;
    text = `${payerName} says they've paid you for ${hangoutTitle}.`;
    actions = button("received", "Yes, I got it") + button("missing", "Not yet", "plain");
  } else {
    title = `${payerName} hasn't paid yet`;
    text = `For ${hangoutTitle}. If you already have it, you can confirm now.`;
    actions = button("received", "I got it", "plain");
  }
  const hasEmail = !!(role === "payer" ? row.payerEmail : row.receiverEmail);
  const stop = !hasEmail
    ? ""
    : stopped
      ? "<p>You won't get any more emails.</p>" + button("resume", "Start emails again", "link")
      : button("stop", "Stop emails to me", "link");
  return page(title, `<h1>${escape(title)}</h1><p>${escape(text)}</p>${amount}${actions}${stop}`);
}
