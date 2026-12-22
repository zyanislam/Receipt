// Sending through Gmail, against a small stand-in for its server.
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { createServer } from "node:net";
import { after, before, test } from "node:test";
import { startService } from "./start.js";

let service, gmail;
let mails = [];
let password = "abcdefghijklmnop";
let refuseRecipient = false;

before(async () => {
  gmail = createServer((socket) => {
    let buffer = "", inData = false;
    const mail = {};
    socket.on("error", () => {});
    socket.write("220 stand-in ready\r\n");
    socket.on("data", (chunk) => {
      buffer += chunk;
      for (;;) {
        const end = buffer.indexOf(inData ? "\r\n.\r\n" : "\r\n");
        if (end < 0) return;
        const line = buffer.slice(0, end);
        buffer = buffer.slice(end + (inData ? 5 : 2));
        if (inData) {
          inData = false;
          mails.push({ ...mail, data: line });
          socket.write("250 OK\r\n");
        } else if (line.startsWith("EHLO")) {
          // In pieces, as a real network does.
          socket.write("250-stand-in\r\n250-SI");
          setTimeout(() => socket.write("ZE 35882577\r\n250 AUTH PLAIN\r\n"), 20);
        } else if (line.startsWith("AUTH PLAIN ")) {
          const [, user, given] = Buffer.from(line.slice(11), "base64").toString().split("\0");
          socket.write(user === "alex@example.com" && given === password ? "235 OK\r\n" : "535-No\r\n535 BadCredentials\r\n");
        } else if (line.startsWith("MAIL FROM:")) { mail.from = line.slice(10); socket.write("250 OK\r\n"); }
        else if (line.startsWith("RCPT TO:")) { mail.to = line.slice(8); socket.write(refuseRecipient ? "550 No\r\n" : "250 OK\r\n"); }
        else if (line === "DATA") { inData = true; socket.write("354 Go\r\n"); }
        else if (line === "QUIT") socket.end("221 Bye\r\n");
      }
    });
  });
  await new Promise((r) => gmail.listen(0, "127.0.0.1", r));
  service = await startService({
    APP_KEY: "k", MAIL_KEY: "abcd efgh ijkl mnop", MAIL_FROM: "alex@example.com", MAIL_URL: `smtp://127.0.0.1:${gmail.address().port}`,
  });
}, { timeout: 60_000 });

after(() => { service?.stop(); gmail?.close(); });

const ask = (changes = {}) => fetch(`${service.base}/v1/requests/${randomUUID()}`, {
  method: "PUT", headers: { authorization: "Bearer k", "content-type": "application/json" },
  body: JSON.stringify({
    hangoutID: randomUUID(), hangoutTitle: "ধানমন্ডি dinner with everyone we know, finally", kind: "settlement", amountMinor: 40000, amountText: "৳400",
    payerID: randomUUID(), payerName: "Rafi", payerEmail: "rafi@example.com", receiverID: randomUUID(), receiverName: "Zoë",
    receiverEmail: null, ownerName: "Alex", replyTo: "alex@example.com", instructions: null, claimed: false, ...changes,
  }),
});
const decodeWords = (text) => text.replace(/\r\n /g, "").replace(/=\?UTF-8\?B\?(.*?)\?=/g, (_, b) => Buffer.from(b, "base64").toString());

test("a whole email arrives, with every letter intact", async () => {
  assert.equal((await ask()).status, 200, service.log());
  const { from, to, data } = mails[0];
  assert.equal(from, "<alex@example.com>");
  assert.equal(to, "<rafi@example.com>");
  const [head] = data.split("\r\n\r\n");
  assert.match(head, /^From: "Alex" <alex@example.com>\r\n/);
  assert.doesNotMatch(head, /Reply-To|Message-ID/, "same as the sender; Gmail makes the id");
  assert.match(head, /\r\nDate: \w{3}, \d{2} \w{3} \d{4} [\d:]{8} \+0000\r\n/);
  const subject = head.match(/\r\nSubject: ((?:.|\r\n )*)\r\n/)[1];
  assert.equal(decodeWords(subject), "Your share of ধানমন্ডি dinner with everyone we know, finally");
  assert.ok(data.split("\r\n").every((l) => l.length <= 78 && /^[\t -~]*$/.test(l)), "short, plain lines");
  const parts = [...data.matchAll(/base64\r\n\r\n([\s\S]*?)\r\n--/g)].map((m) => Buffer.from(m[1], "base64").toString());
  assert.equal(parts.length, 2);
  assert.match(parts[0], /comes to ৳400, to Zoë[\s\S]*\/p\//);
  assert.match(parts[1], /^<!doctype html>/);
});

test("a name can't add headers", async () => {
  mails = [];
  await ask({ ownerName: "Alex\r\nBcc: x@example.com", receiverName: 'Sam" <x@example.com>' });
  assert.doesNotMatch(mails[0].data.split("\r\n\r\n")[0], /^Bcc:/m);
  assert.equal(mails[0].to, "<rafi@example.com>");
});

test("a refused password or address is reported, and nothing is kept", async () => {
  mails = [];
  password = "changed";
  assert.equal((await ask()).status, 502);
  password = "abcdefghijklmnop";
  refuseRecipient = true;
  assert.equal((await ask()).status, 502);
  refuseRecipient = false;
  assert.equal(mails.length, 0);
  assert.match(service.log(), /Gmail answered 535 to sign-in/);
  assert.doesNotMatch(service.log(), /Email not sent.*(rafi|alex)@/);
});
