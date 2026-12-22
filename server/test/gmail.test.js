// Sending through gmail-script.js: the real script, run here with stand-ins for Google's services.
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { readFileSync } from "node:fs";
import { createServer } from "node:http";
import { after, before, beforeEach, test } from "node:test";
import vm from "node:vm";
import { startService } from "./start.js";

let service, google;
let sent = [], failing = false, broken = false, answers = 0;

const script = vm.createContext({
  MailApp: {
    getRemainingDailyQuota: () => 100,
    sendEmail: (to, subject, text, options) => {
      if (failing) throw new Error("Service invoked too many times for one day: email.");
      sent.push({ to, subject, text, ...options });
    },
  },
  ContentService: { MimeType: { JSON: "json" }, createTextOutput: (text) => ({ text, setMimeType() { return this; } }) },
});
vm.runInContext(readFileSync(new URL("../gmail-script.js", import.meta.url), "utf8").replace("__SECRET__", "s3cret"), script);
const run = (contents) => script.doPost({ postData: { contents } }).text;

before(async () => {
  const replies = new Map();
  google = createServer((req, res) => {
    if (req.method === "GET") return res.end(replies.get(req.url));
    let body = "";
    req.on("data", (c) => (body += c)).on("end", () => {
      if (broken) return res.end("<html>Sorry, unable to open the file</html>");
      // Google answers from another address, after a redirect.
      const path = `/echo/${++answers}`;
      replies.set(path, run(body));
      res.writeHead(302, { location: path }).end();
    });
  });
  await new Promise((r) => google.listen(0, "127.0.0.1", r));
  service = await startService({
    APP_KEY: "k", MAIL_KEY: "https://script.google.com/macros/s/abc/exec#s3cret", MAIL_FROM: "alex@example.com", MAIL_NAME: "Alexander Doe",
    MAIL_URL: `http://127.0.0.1:${google.address().port}/`,
  });
}, { timeout: 60_000 });

after(() => { service?.stop(); google?.close(); });
beforeEach(async () => {
  sent = [];
  failing = broken = false;
  await fetch(`${service.base}/v1/requests`, { method: "DELETE", headers: { authorization: "Bearer k" } });
});

const ask = (changes = {}) => fetch(`${service.base}/v1/requests/${randomUUID()}`, {
  method: "PUT", headers: { authorization: "Bearer k", "content-type": "application/json" },
  body: JSON.stringify({
    hangoutID: randomUUID(), hangoutTitle: "ধানমন্ডি dinner", kind: "settlement", amountMinor: 40000, amountText: "৳400",
    payerID: randomUUID(), payerName: "Rafi", payerEmail: "rafi@example.com", receiverID: randomUUID(), receiverName: "Zoë",
    receiverEmail: null, ownerName: "Alex", replyTo: "alex@example.com", instructions: null, claimed: false, ...changes,
  }),
});

test("a whole email is sent once, as the owner", async () => {
  assert.equal((await ask()).status, 200, service.log());
  assert.equal(sent.length, 1);
  const [mail] = sent;
  assert.equal(mail.to, "rafi@example.com");
  assert.equal(mail.subject, "Your share of ধানমন্ডি dinner");
  assert.equal(mail.name, "Alexander Doe", "the account's name, not the app's");
  assert.equal(mail.replyTo, undefined, "same as the sender");
  assert.match(mail.text, /You owe Zoë ৳400/);
  assert.match(mail.htmlBody, /<table role="presentation"/);
  await ask({ replyTo: "other@example.com" });
  assert.equal(sent[1].replyTo, "other@example.com");
});

test("nothing is kept when Google can't send it, or the script is gone", async () => {
  failing = true;
  assert.equal((await ask()).status, 502);
  failing = false;
  broken = true;
  assert.equal((await ask()).status, 502);
  assert.equal(sent.length, 0);
  const list = await (await fetch(`${service.base}/v1/requests`, { headers: { authorization: "Bearer k" } })).json();
  assert.equal(list.requests.length, 0);
});

test("the script only works with its secret", () => {
  const mail = { to: "x@example.com", subject: "s", text: "t", html: "h", name: "n" };
  for (const body of [JSON.stringify(mail), JSON.stringify({ ...mail, secret: "wrong" }), "not json", "{}"]) {
    assert.equal(JSON.parse(run(body)).ok, false);
  }
  assert.equal(sent.length, 0);
  assert.deepEqual(JSON.parse(run(JSON.stringify({ secret: "s3cret", check: true }))), { ok: true, left: 100 });
  assert.equal(sent.length, 0, "checking sends nothing");
});
