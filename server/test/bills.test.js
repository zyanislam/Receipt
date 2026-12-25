// One link for the whole group: friends say what they had. Runs the real service locally.
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { after, before, beforeEach, test } from "node:test";
import { startService } from "./start.js";

const KEY = "test-app-key";
let base, service;

before(async () => {
  service = await startService({ APP_KEY: KEY, MAIL_KEY: "xkeysib-test", MAIL_FROM: "sender@example.com", MAIL_URL: "http://127.0.0.1:9/" });
  base = service.base;
}, { timeout: 60_000 });
after(() => service?.stop());
beforeEach(() => api("DELETE", "requests"));

const api = (method, path, body, key = KEY) => fetch(`${base}/v1/${path}`, {
  method, headers: { authorization: `Bearer ${key}`, "content-type": "application/json" }, body: body && JSON.stringify(body),
});
const bills = async () => (await (await api("GET", "requests")).json()).bills;
const get = async (link, query = "") => (await fetch(link + query)).text();
const pick = (link, person, ...lines) =>
  fetch(link, { method: "POST", body: new URLSearchParams([["who", person.id], ...lines.map((l) => ["line", l.id])]) });
const answersOf = async (id) => Object.fromEntries((await bills()).find((b) => b.id === id).answers.map((a) => [a.person, a.lines]));
const checked = (html) => [...html.matchAll(/value="([0-9a-f]+)" checked/g)].map((m) => m[1]);

const alex = { id: randomUUID(), name: "Alex", isOwner: true };
const ana = { id: randomUUID(), name: "Ana" }, rafi = { id: randomUUID(), name: "Rafi" };
const line = (id, title, priceText, ...pickedBy) => ({ id, title, priceText, pickedBy: pickedBy.map((p) => p.id) });
const steak = line("aaaaaaaa01", "Steak", "$24.00"), pizza = line("aaaaaaaa02", "Pizza", "$18.00"), water = line("aaaaaaaa03", "Water", "$3.00");

async function send(changes = {}, id = randomUUID()) {
  const response = await api("PUT", `bills/${id}`, { title: "Green Garden", ownerName: "Alex", people: [alex, ana, rafi], lines: [steak, pizza, water], ...changes });
  assert.equal(response.status, 200, await response.clone().text());
  return { id, link: (await response.json()).link };
}

test("everyone picks on one link, and the app hears who had what", async () => {
  const { id, link } = await send();
  assert.match(link, new RegExp(`/b/${id}/[0-9a-f]{32}$`));
  const start = await get(link);
  assert.match(start, /Who are you\?/);
  assert.match(start, /Ana[\s\S]*Rafi/);
  assert.doesNotMatch(start, new RegExp(alex.id), "the owner picks in the app");

  const page = await get(link, `?who=${ana.id}`);
  assert.match(page, /Ana, what did you have\?[\s\S]*Steak[\s\S]*\$24\.00/);
  assert.deepEqual(checked(page), []);

  assert.match(await (await pick(link, ana, steak, pizza)).text(), /Thanks, Ana[\s\S]*Steak[\s\S]*Pizza/);
  assert.match(await get(link, `?who=${rafi.id}`), /Pizza<small>also Ana<\/small>/);
  await pick(link, rafi, pizza);
  assert.deepEqual(await answersOf(id), { [ana.id]: [steak.id, pizza.id], [rafi.id]: [pizza.id] });
  assert.match(await get(link), /Ana<\/span>[\s\S]*picked/);
});

test("opening the link changes nothing, and its preview gives nothing away", async () => {
  const { id, link } = await send();
  await get(link); await get(link, `?who=${ana.id}`); await get(link, `?who=${ana.id}&line=${steak.id}`);
  await fetch(link, { method: "HEAD" });
  assert.deepEqual(await answersOf(id), {});
  const title = (await get(link)).match(/<title>(.*?)<\/title>/)[1];
  assert.equal(title, "What did you have?");
});

test("friends answering at the same moment all count", async () => {
  const people = Array.from({ length: 12 }, (_, i) => ({ id: randomUUID(), name: `Friend ${i}` }));
  const { id, link } = await send({ people: [alex, ...people] });
  await Promise.all(people.map((p, i) => pick(link, p, ...(i % 2 ? [pizza] : [steak, pizza]))));
  const answers = await answersOf(id);
  assert.equal(Object.keys(answers).length, 12);
  people.forEach((p, i) => assert.deepEqual(answers[p.id], i % 2 ? [pizza.id] : [steak.id, pizza.id]));
});

test("someone can change their mind, or have had nothing of their own", async () => {
  const { id, link } = await send();
  await pick(link, ana, steak);
  const again = await get(link, `?who=${ana.id}&change`);
  assert.deepEqual(checked(again), [steak.id]);
  assert.match(await (await pick(link, ana)).text(), /only what the whole table shared/);
  assert.deepEqual(await answersOf(id), { [ana.id]: [] });
});

test("what the owner already set is ticked, until that person answers", async () => {
  const { link } = await send({ lines: [line(steak.id, "Steak", "$24.00", ana, alex), pizza] });
  const page = await get(link, `?who=${ana.id}`);
  assert.deepEqual(checked(page), [steak.id]);
  assert.match(page, /Steak<small>also Alex<\/small>/);
  await pick(link, ana, pizza);
  assert.doesNotMatch(await get(link, `?who=${rafi.id}`), /Steak<small>also[^<]*Ana/);
});

test("sending a fixed bill again keeps the link and the other answers", async () => {
  const { id, link } = await send();
  await pick(link, ana, steak, water); await pick(link, rafi, pizza);
  const fixed = line("aaaaaaaa09", "Steak", "$26.00");
  assert.equal((await send({ people: [alex, ana], lines: [fixed, pizza, water] }, id)).link, link);
  assert.deepEqual(await answersOf(id), { [ana.id]: [water.id] }, "the changed item is asked again, and Rafi isn't on it any more");
});

test("once used, everything about it is gone", async () => {
  const { id, link } = await send();
  await pick(link, ana, steak);
  assert.equal((await api("POST", `bills/${id}/close`)).status, 200);
  assert.deepEqual(await bills(), []);
  const page = await get(link, `?who=${ana.id}`);
  assert.match(page, /All done/);
  assert.doesNotMatch(page, /Ana|Steak|Garden/);
  await pick(link, ana, pizza);
  assert.deepEqual(await bills(), [], "too late to answer");
  await api("POST", `bills/${id}/close`);
  // Asking again starts fresh.
  await send({}, id);
  assert.deepEqual(await answersOf(id), {});
});

test("deleting everything online takes bills too", async () => {
  const { link } = await send();
  await pick(link, ana, steak);
  await api("DELETE", "requests");
  assert.deepEqual(await bills(), []);
  assert.equal((await fetch(link)).status, 404);
});

test("wrong links show nothing about the bill, and the app's side needs the key", async () => {
  const { id, link } = await send();
  for (const bad of [link.slice(0, -1), `${base}/b/${id}`, `${base}/b/${id}/${"0".repeat(32)}`, link.replace("/b/", "/p/"), link.replace(`/b/${id}/`, `/p/${id}/payer/`)]) {
    const response = await fetch(bad);
    assert.equal(response.status, 404, bad);
    assert.doesNotMatch(await response.text(), /Garden|Ana|Steak/);
  }
  const wrong = link.replace(/.$/, (c) => (c === "0" ? "1" : "0"));
  assert.equal((await pick(wrong, ana, steak)).status, 404);
  assert.deepEqual(await answersOf(id), {});
  assert.equal((await api("PUT", `bills/${id}`, {}, "wrong")).status, 401);
  assert.equal((await api("POST", `bills/${id}/close`, undefined, "wrong")).status, 401);
});

test("only people on the bill can answer, and only with its items", async () => {
  const { id, link } = await send();
  await pick(link, { id: randomUUID() }, steak);
  await pick(link, alex, steak);
  await pick(link, { id: "x" }, steak);
  await pick(link, ana, { id: "bbbbbbbb01" }, steak);
  assert.deepEqual(await answersOf(id), { [ana.id]: [steak.id] });
});

test("the app's list has no names, items or prices, and names can't inject HTML", async () => {
  const { link } = await send({ title: "<b>Garden</b>", people: [alex, { ...ana, name: "<script>x</script>" }], lines: [line(steak.id, "<img src=x>", "$24.00")] });
  const list = await bills();
  assert.deepEqual(Object.keys(list[0]).sort(), ["answers", "id", "lines", "people"]);
  // The whole price: the ids are random, and now and then have a "24" of their own.
  for (const secret of ["Alex", "script", "img", "Garden", "24.00"]) assert.ok(!JSON.stringify(list).includes(secret), secret);
  for (const query of ["", `?who=${ana.id}`]) assert.doesNotMatch(await get(link, query), /<script>|<img|<b>/);
  await pick(link, ana, steak);
  assert.doesNotMatch(await get(link, `?who=${ana.id}`), /<script>|<img|<b>/);
  assert.match((await fetch(link)).headers.get("content-security-policy"), /default-src 'none'/);
});

test("bad bills are refused", async () => {
  for (const bad of [{ title: " " }, { people: [] }, { people: [alex] }, { people: [ana, ana] }, { lines: [] }, { lines: [steak, steak] },
    { lines: [{ ...steak, id: "\"><b>" }] }, { lines: [{ ...steak, pickedBy: [randomUUID()] }] }, { lines: [{ ...steak, title: "" }] }, { lines: [null] }]) {
    const body = { title: "Green Garden", ownerName: "Alex", people: [alex, ana], lines: [steak], ...bad };
    assert.equal((await api("PUT", `bills/${randomUUID()}`, body)).status, 400, JSON.stringify(bad));
  }
  assert.deepEqual(await bills(), []);
});
