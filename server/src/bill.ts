import { escape, page } from "./html.ts";
import type { Bill } from "./types.ts";

const names = (all: string[]): string => (all.length < 2 ? all.join("") : `${all.slice(0, -1).join(", ")} and ${all.at(-1)}`);

/**
 * Where friends say what they had: who are you, then the items. No script and no cookies. Only the button changes
 * anything, so a chat app that opens the link for its preview doesn't, and its preview gives nothing away.
 */
export function billPage(bill: Bill, path: string, who: string | null, change: boolean): Response {
  const title = "What did you have?";
  const me = bill.people.find((p) => p.id === who && !p.isOwner);
  if (!me) return page(title, whoAreYou(bill, path));
  const answer = bill.answers.find((a) => a.person === me.id);
  return page(title, answer && !change ? thanks(bill, path, me, answer.lines) : items(bill, path, me, answer?.lines));
}

function whoAreYou(bill: Bill, path: string): string {
  const people = bill.people.filter((p) => !p.isOwner).map((p) => {
    const done = bill.answers.some((a) => a.person === p.id);
    return `<li><a class="name" href="${path}?who=${p.id}"><span class="what">${escape(p.name)}</span><span aria-hidden="true">${done ? "" : "&rarr;"}</span>${done ? "<small>picked</small>" : ""}</a></li>`;
  });
  return `<h1>Who are you?</h1><p>${escape(bill.ownerName)} is splitting ${escape(bill.title)}. Tap your name, then what you had.</p><ul class="list">${people.join("")}</ul>`;
}

function items(bill: Bill, path: string, me: { id: string; name: string }, mine: string[] | undefined): string {
  const rows = bill.lines.map((line) => {
    const checked = mine ? mine.includes(line.id) : line.pickedBy.includes(me.id);
    const others = bill.people.filter((p) => {
      if (p.id === me.id) return false;
      const answer = bill.answers.find((a) => a.person === p.id);
      return answer ? answer.lines.includes(line.id) : line.pickedBy.includes(p.id);
    });
    const also = others.length ? `<small>also ${escape(names(others.map((p) => p.name)))}</small>` : "";
    return `<li><label><input type="checkbox" name="line" value="${line.id}"${checked ? " checked" : ""}><span class="what">${escape(line.title)}${also}</span><span>${escape(line.priceText)}</span></label></li>`;
  });
  return `<h1>${escape(me.name)}, what did you have?</h1><p>${escape(bill.title)}. Tick what you shared too. Leave what the whole table had.</p>
<form method="post" action="${path}"><input type="hidden" name="who" value="${me.id}"><ul class="list">${rows.join("")}</ul><button>That's all I had</button></form>
<a class="link" href="${path}">I'm not ${escape(me.name)}</a>`;
}

function thanks(bill: Bill, path: string, me: { id: string; name: string }, mine: string[]): string {
  const had = bill.lines.filter((l) => mine.includes(l.id));
  const list = had.length
    ? `<ul class="list">${had.map((l) => `<li><span class="name"><span class="what">${escape(l.title)}</span><span>${escape(l.priceText)}</span></span></li>`).join("")}</ul>`
    : "<p>You had only what the whole table shared.</p>";
  return `<h1>Thanks, ${escape(me.name)}</h1><p>${escape(bill.ownerName)} checks it and works out what everyone owes, tax and tip included.</p>${list}
<a class="link" href="${path}?who=${me.id}&amp;change">Change what I had</a>`;
}
