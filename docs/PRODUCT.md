# Product Plan — Receipt

## 1. What it is

A personal iOS app for splitting the cost of a hangout with friends. **You** are the only user: it's your ledger. Friends don't need the app. You add the people, the expenses and the exceptions, and Receipt tells everyone what they owe and keeps track of who has paid.

## 2. Principles

1. **Fast at the table.** Creating a hangout and splitting a bill should take under 30 seconds for the common case (equal split).
2. **Exceptions are first-class, not hacks.** "I'll pay more", "she's not sharing", "he's covering her" are normal, so they get one-tap controls.
3. **Always explainable.** Every amount can be tapped to show *why* (equal share + extra item + covering someone).
4. **Never loses a cent.** Shares always add up exactly to the total. Rounding is deterministic and visible.
5. **Memory.** Every hangout is saved. Unpaid balances follow people across hangouts.
6. **Clean, quiet UI.** Visual design comes later (see [DESIGN.md](DESIGN.md)). The architecture keeps styling separate so the design can be applied without touching the logic.

## 3. Core concepts

| Concept | Meaning |
|---|---|
| **Person** | Someone you hang out with. Saved once, reused in every hangout. "Me" is a special person. |
| **Group** | A saved set of people ("Uni gang") so you can add them all at once. Optional. |
| **Hangout** | One outing: a title, a date, its members, expenses, rules and payments. |
| **Member** | A person taking part in one hangout. |
| **Expense** | One bill inside a hangout (dinner, cab, movie tickets). It has an amount, who paid it, and who shares it. |
| **Rule (exception)** | A change from the equal split, for one expense or the whole hangout. |
| **Share** | What a member is responsible for after all rules. |
| **Settlement** | The payments needed so everyone is square ("Ana pays you 600"). |
| **Payment** | A record that someone paid. Checking someone off creates one. |

## 4. The exceptions (rules)

These are the scenarios Receipt must handle. Exact maths is in [SPLIT_RULES.md](SPLIT_RULES.md).

| # | Scenario | Rule | Effect |
|---|---|---|---|
| R1 | Everyone pays the same | **Equal** (default) | Total ÷ number of people sharing |
| R2 | "I'll give more" / "She'll give exactly 150" | **Fixed amount** | That amount is taken off the total first; the rest is split among everyone else |
| R3 | "He's here but not sharing this" | **Excluded** | Pays 0 for that expense (or for the whole hangout); others split it |
| R4 | "Rafi is paying for Sam tonight" | **Covered by** | Both shares are still calculated separately, but Rafi is responsible for both. Shown separately *and* together |
| R5 | "She had her own cocktail" | **Extra item** | That item is charged to her alone, then the rest is split as usual |
| R6 | "He ate twice as much" | **Weight** | Shares by weight (1×, 1.5×, 2×) instead of equally |
| R7 | "Ana gives 1000 for the whole night" | **Fixed for hangout** | Her total across all expenses is set to 1000; the difference is spread over the others |
| R8 | "Only three of us took the cab" | **Expense participants** | An expense is shared only by the members you tick |

Rules can be combined, e.g. *I pay fixed 600, Tia is excluded, Ana has an extra cocktail and Rafi covers Sam*. All within one bill.

### Coverage details (R4)
- Coverage can apply to **one expense** or the **whole hangout**.
- The covered person's line says "Covered by Rafi". Rafi's line shows `Rafi 400 + Sam 400 = 800`.
- Optional **IOU tracking**: also note that Sam owes Rafi 400 privately, so it can be checked off later.
- Chains are resolved (A covers B, B covers C → A pays for all three). Loops are rejected.

## 5. Payment tracking

- Each hangout has a **Settle** view: one row per person who owes or is owed.
- **Check off** a person → records a payment for their outstanding amount. Uncheck → removes it.
- **Partial payments** ("paid 200 of 600 so far") are kept as payment records. The row shows what's left.
- If an expense is edited after someone paid, balances are recalculated from the **recorded payments**, so nothing breaks. The row shows "paid 450, now owes 30 more" or "overpaid 20".
- A hangout is **Settled** when every balance is zero (within rounding).
- **People tab**: each friend shows their total outstanding across *all* hangouts, with a drill-down. Balances are kept per currency and never added across currencies.

## 6. Who paid

- Default: **you paid** each expense (the common case).
- Any member can be set as the payer of an expense (Ana paid for the cab).
- *Who's paying?* on a hangout picks the payer of the next bill: by luck, with the same chance for everyone, or whoever owes the most in this hangout. It only fills in the payer, and saves nothing itself.
- Settlement then nets everything so the fewest payments are needed (option: show direct debts per expense instead).
- Multiple payers for one bill is a later feature (see [ROADMAP.md](ROADMAP.md)).

## 7. Screens (functional, before visual design)

1. **Hangouts (home)** — list grouped by Open / Settled, newest first. Each card: title, date, total, "3 of 5 paid". Button: New hangout.
2. **New hangout** — title (auto "Hangout · 21 Dec"), date, pick people or a group.
3. **Hangout detail** — members, expenses, totals per person, Settle button.
4. **Expense editor** — amount (or subtotal + tax % + tip %, both worked out on the subtotal), title, paid by, who shares it, per-member rules.
5. **Member rule sheet** — opened by tapping a member in an expense or hangout: Equal / Fixed / Excluded / Weight / Extra items / Covered by.
6. **Breakdown** — tap a person's amount to see each line that makes it up.
7. **Settle** — who pays whom, check-offs, partial payments, share summary.
8. **People** — friends, outstanding balances, history per person.
9. **Settings** — currency, rounding, default payer, data export.

## 8. Sharing

Share buttons put plain text in the share sheet (WhatsApp, Messenger, iMessage…). They use real names, including yours from the People tab.

**Whole hangout** (hangout screen → Share summary):

```
Dinner · Dec 21, 2026
Total: $2,000.00

Alex: $600.00
Ana: $600.00 (incl. Cocktail $200.00)
Rafi: $800.00 (incl. Sam's $400.00)
Sam: covered by Rafi

Still to pay:
• Rafi → Alex: $800.00
• Ana → Alex: $600.00

Pay by bank transfer.
```

**One person** (their breakdown → share): their lines, their share, whom to pay, and your payment instructions.

Later: a designed image card (from the design you provide).

**Friends pick their items** (needs the online service): *Let friends pick* on a saved bill makes one link for everyone who shares it. They tap their name and tick what they had. The hangout shows how many have picked, Settle up says its amounts may still change, and the bill itself changes only when you've checked the picks and tap *Use these*. What nobody ticks stays shared by everyone.

## 9. Settings

App-wide defaults for new hangouts (each hangout can change its own in Hangout settings):
- **Currency**. A hangout's currency can only change before expenses or payments are in. One bill can be in another currency, with the rate or what it cost typed in.
- **Rounding**: Exact / Whole numbers / Nearest 5 / Nearest 10. Everyone except whoever paid gets a round number; the payer takes the difference.
- **Settle up**: Fewest payments (default) / Pay back whoever paid.
- **Payment instructions**, added to shared summaries.
- **Export**: full JSON copy, or a CSV with each person's share and balance per hangout.
- **Import**: restore a JSON copy, either added to what's on the phone (hangouts already there are skipped; the backup's "you" becomes this phone's "you") or replacing everything. Files are checked before anything changes.

## 10. Out of scope for v1

- Accounts, sign-in, friends using the app, sending payment requests.
- Actually moving money (Receipt only *tracks* payments).
- ~~Multi-currency inside one hangout.~~ Since 0.22.0 a bill can be in another currency; balances stay in the hangout's. No live rates: the app would have to contact someone, and the bank's rate differs anyway.
- Receipt scanning (planned for later).

## 11. Open questions for you

1. Default currency and rounding unit you use most?
2. ~~Should "Me" always be part of every hangout?~~ For now Me is selected by default and can be unticked.
3. Do you want iCloud sync across devices in v1, or later?
4. Final app name?
