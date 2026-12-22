import { connect } from "cloudflare:sockets";
import type { Mail } from "./mail.ts";

const encoder = new TextEncoder();

function base64(text: string): string {
  let binary = "";
  for (const byte of encoder.encode(text)) binary += String.fromCharCode(byte);
  return btoa(binary);
}

/** Header text with any language's letters: RFC 2047 words of at most 75 characters. */
export function headerText(text: string): string {
  if (/^[ -~]*$/.test(text) && !text.includes("=?") && text.length <= 60) return text;
  const words: string[] = [];
  let part = "";
  for (const character of text) {
    if (encoder.encode(part + character).length > 42) {
      words.push(part);
      part = "";
    }
    part += character;
  }
  words.push(part);
  return words.map((word) => `=?UTF-8?B?${base64(word)}?=`).join("\r\n ");
}

const body = (text: string) => base64(text).replace(/.{76}(?=.)/g, "$&\r\n");

/** The whole email. Everything from outside is encoded, or was checked by validate.ts. */
export function message(mail: Mail, from: string, senderName: string, replyTo: string | null): string {
  const boundary = `receipt-${crypto.randomUUID()}`;
  const name = headerText(senderName);
  return [
    `From: ${name === senderName ? `"${senderName}"` : name} <${from}>`,
    `To: <${mail.to}>`,
    ...(replyTo ? [`Reply-To: <${replyTo}>`] : []),
    `Subject: ${headerText(mail.subject)}`,
    `Date: ${new Date().toUTCString().replace("GMT", "+0000")}`,
    // No Message-ID: Gmail adds its own, and one it didn't make looks forged.
    "MIME-Version: 1.0",
    `Content-Type: multipart/alternative;\r\n boundary="${boundary}"`,
    "",
    ...(["plain", "html"] as const).flatMap((type) => [
      `--${boundary}`,
      `Content-Type: text/${type}; charset=utf-8`,
      "Content-Transfer-Encoding: base64",
      "",
      body(type === "plain" ? mail.text : mail.html),
    ]),
    `--${boundary}--`,
    "",
  ].join("\r\n");
}

/** Sends through Gmail with an app password. `server` is for tests: "smtp://127.0.0.1:2525", unencrypted. */
export async function sendWithGmail(
  user: string, password: string, mail: Mail, senderName: string, replyTo: string | null, server?: string,
): Promise<void> {
  const test = server ? new URL(server) : null;
  const socket = connect(
    test ? { hostname: test.hostname, port: Number(test.port) } : { hostname: "smtp.gmail.com", port: 465 },
    { secureTransport: test ? "off" : "on", allowHalfOpen: false },
  );
  let timer: ReturnType<typeof setTimeout> | undefined;
  const timeout = new Promise<never>((_, reject) => {
    timer = setTimeout(() => reject(new Error("Gmail didn't answer in time")), 20_000);
  });
  try {
    await Promise.race([timeout, talk(socket, user, password, message(mail, user, senderName, replyTo))]);
  } finally {
    if (timer) clearTimeout(timer);
    await socket.close().catch(() => {});
  }

  async function talk(socket: Socket, user: string, password: string, data: string): Promise<void> {
    const reader = socket.readable.pipeThrough(new TextDecoderStream()).getReader();
    const writer = socket.writable.getWriter();
    let buffer = "";

    /** Reads one whole reply ("250-…" lines, then "250 …") and checks its code. */
    async function expect(code: number, step: string): Promise<void> {
      for (;;) {
        const last = buffer.match(/^(\d{3})(?: .*)?\r?\n/m);
        if (last) {
          buffer = buffer.slice(last.index! + last[0].length);
          // The step and code only: Gmail's words can repeat addresses.
          if (Number(last[1]) !== code) throw new Error(`Gmail answered ${last[1]} to ${step}`);
          return;
        }
        const { value, done } = await reader.read();
        if (done) throw new Error(`Gmail hung up at ${step}`);
        buffer += value;
      }
    }
    async function say(line: string, code: number, step: string): Promise<void> {
      await writer.write(encoder.encode(`${line}\r\n`));
      await expect(code, step);
    }

    await expect(220, "connect");
    await say("EHLO localhost", 250, "hello");
    await say(`AUTH PLAIN ${base64(`\0${user}\0${password}`)}`, 235, "sign-in");
    await say(`MAIL FROM:<${user}>`, 250, "sender");
    await say(`RCPT TO:<${mail.to}>`, 250, "recipient");
    await say("DATA", 354, "data");
    await say(`${data.replace(/^\./gm, "..")}\r\n.`, 250, "message");
    // Accepted. Whatever happens while saying goodbye doesn't matter.
    await writer.write(encoder.encode("QUIT\r\n")).catch(() => {});
  }
}
