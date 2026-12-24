# Split Engine Spec

The rules behind every number Receipt shows. This file is the source of truth for the `SplitKit` package: every worked example below becomes a unit test.

## 1. Money

- All amounts are **integers in minor units** (cents, paisa): `Int64`. Never `Double`.
- Input is parsed with `Decimal` and converted once, at the edge.
- A hangout has one currency (ISO 4217 code) and its minor-unit exponent (2 for most, 0 for JPY). A bill can be printed in another one: see §12.
- **Rounding unit `u`** (in minor units): `1` (0.01), `100` (1), `500` (5), `1000` (10). Set per hangout, default from settings.

> Examples below use whole numbers for readability. Assume `u = 1` (0.01) unless stated.

## 2. Inputs

```
Hangout
  members: [Member]            ordered (order = tie-break order)
  hangoutRules: [Rule]         scope = whole hangout
  expenses: [Expense]
  payments: [Payment]

Expense
  total: Money                 final amount paid, tax/tip included
  payer: MemberID              pays whatever coPayers didn't
  coPayers: [MemberID: Money]  what others put in, at most `total` together (usually empty)
  participants: Set<MemberID>  who shares this expense (default: all members)
  rules: [Rule]                scope = this expense only
```

### Rule kinds

| Kind | Fields | Scope |
|---|---|---|
| `excluded` | member | expense or hangout |
| `fixed` | member, amount | expense |
| `fixedForHangout` | member, amount | hangout |
| `extra` | member, title, amount | expense |
| `weight` | member, weight (hundredths: `150` = 1.5×) | expense or hangout |
| `coveredBy` | member, coverer, trackIOU: Bool | expense or hangout |

Hangout-scope `excluded`, `weight` and `coveredBy` apply to every expense unless the expense has its own rule for that member (the expense rule wins).

## 3. Algorithm — one expense

Let `T` be the expense total.

1. **Participants.** `P = participants − excluded`. Keep member order.
2. **Extras.** `E = Σ extra amounts`. An extra may belong to any member in `participants`, even an excluded one ("not sharing, but had a coffee"). A member can have several extras.
3. **Fixed.** `F = Σ fixed amounts`. A fixed member's share is *exactly* their fixed amount: they cannot also have extras or a weight (the UI hides them; the engine rejects them).
4. **Remainder.** `R = T − E − F`. `Pool = P − fixed members`.
   - `R < 0` → error `overAllocated(by: −R)`.
   - `R > 0` and `Pool` empty → error `nothingLeftToSplit(R)`.
   - `R = 0` and `Pool` not empty → pool members get 0 (warning `poolGetsNothing`).
5. **Weighted split** of `R` over `Pool` with weights (default `100`), see §5.
6. **Share** of each member = split part + their extras, or their fixed amount. Members not in `participants` and excluded members without extras get 0.
7. **Responsibility.** For every `coveredBy` rule, follow the chain to the root coverer and move the covered member's share onto them. Covered member's responsibility = 0. The breakdown names the root coverer ("Covered by Ana"), even through a chain.

**Invariant (tested on every run):** `Σ shares = T` and `Σ responsibility = T`.

## 4. Algorithm — whole hangout

1. Run §3 for every expense.
2. **Totals.** `S[m] = Σ shares` per member (before coverage).
3. **Fixed for hangout.** For each member `f` with `fixedForHangout(F_f)`:
   - `delta += S[f] − F_f`, then `S[f] = F_f`.
   - Eligible: members not fixed-for-hangout, not excluded at hangout scope, with `S[m] > 0`.
   - Spread `delta` over eligible members **proportionally to `S[m]`** (§5 with weights = `S[m]`). If every expense was an equal split, that's the same as an equal spread. The **main payer** (whoever paid the most; ties → earlier member) takes the rounding leftover.
   - Several fixed-for-hangout members are handled one at a time, in member order.
   - `delta` may be negative (she gives *more* than her share, so others pay less). If anyone would go below 0 → error `adjustmentTooLarge`.
   - No eligible members and `delta ≠ 0` → error `nothingLeftToSplit`.
4. **Coverage** (§3 step 7): expense shares use the coverage for that expense (expense rule, else hangout rule); hangout adjustments use hangout-scope coverage only.
5. **Settlement** (§6).

## 5. Weighted split and rounding

`split(R, pool, weights, u, payer)`:

1. `units = R / u` (integer division), `residue = R − units·u`.
2. `W = Σ weights`. For each member: `exact = units · w / W`. Give each `floor(exact)` units.
3. Hand out the units left over, one each, to the largest fractional parts. **Ties:** payer first, then member order.
4. Multiply by `u`. Add `residue` (always `< u`) to the payer if they're in the pool, otherwise to the first pool member.

So with rounding on, **everyone except the payer gets a round number, and the payer takes up the difference.** The result is deterministic: same input, same output, every time.

## 6. Settlement

1. **Net balance** per member: `net = paid − responsible` (positive = is owed money).
   `paid` = Σ what they put in. An expense's payer put in its total minus what its other payers did, so contributions always add up.
2. **Apply payments.** Payment `from → to, amount`: `net[from] += amount`, `net[to] −= amount`.
3. **Transfers (Simplified, default).** Repeatedly match the largest debtor with the largest creditor and transfer `min(|debt|, credit)`. Ties by member order. This gives at most `n − 1` transfers.
4. **Transfers (Direct, option).** Within one expense, take `contribution − responsible` per person. Everyone below zero pays back everyone above it, in proportion to what each is still out of pocket (to the minor unit, leftovers as in §5). With one payer that is simply `responsible → payer`. Sum `responsible → payer` per pair across expenses, cancel opposite directions, subtract payments between the pair. Hangout adjustments (§4 step 3) are settled with the main payer.
5. **Status.** Member settled when `net == 0`. Hangout settled when all are.

Because balances are always recomputed from expenses and **recorded payments** (never from a stored "paid" checkbox), editing an expense after people paid just changes what's left: "paid 400, owes 30 more" or "overpaid 20".

**Check off** = record a payment equal to that member's current outstanding transfer(s). **Uncheck** = delete those payments.

### Coverage IOUs
If `coveredBy.trackIOU` is on, the engine also outputs a private IOU `covered → coverer` for the covered amount. In a chain each hop is its own IOU (Sam → Rafi for Sam's share; Rafi → Ana for Rafi's and Sam's). IOUs live outside the hangout settlement (they're between two friends) and are checked off with `iou` payments, which don't affect the settlement.

## 7. Explanation lines

Every member's amount comes with lines the UI shows in the Breakdown view:

```
equalShare(amount, among: n)        "Equal share of Dinner (÷4)"     300
weightedShare(amount, weight)       "Pizza at 2×"                    500
fixed(amount)                       "Fixed amount"                   600
extra(title, amount)                "Cocktail"                       200
rounding(amount)                    "Rounding"                        +1
hangoutAdjustment(for: member, amt) "Ana's fixed total"              +50
covering(member, amount)            "Covering Sam"                  +400
coveredBy(member)                   "Covered by Rafi"                  —
```

## 8. Validation

**Errors** (block saving the expense), as `SplitError`:

| Error | When |
|---|---|
| `overAllocated` | Fixed amounts + extras > total |
| `nothingLeftToSplit` | Money left but nobody (with weight > 0) to split it; also for fixed-for-hangout with nobody eligible |
| `adjustmentTooLarge` | A fixed-for-hangout amount would push someone below zero |
| `coverageCycle` | Members cover each other in a loop, or someone covers themself |
| `conflictingRules` | Fixed with extra/weight/excluded, excluded with weight, fixed-for-hangout with hangout exclusion |
| `duplicateRule` | Same rule kind twice for one member in one place (extras may repeat) |
| `invalidScope` | `fixed`/`extra` on the hangout, `fixedForHangout` on an expense |
| `notAParticipant` | Fixed amount or extra for someone not sharing the expense |
| `unknownMember`, `duplicateMember`, `payerNotMember` | Ids that don't match the members, or a payer who is also an "other" payer |
| `paidTooMuch` | The other payers put in more than the total |
| `negativeAmount`, `invalidWeight`, `invalidRoundingUnit` | Bad numbers (payments must be > 0) |

**Warnings** (allowed, shown): `poolGetsNothing`, `coveringExcludedMember`, `payerNotSharing` (fine: "I paid but didn't eat"), `zeroWeight`.

## 9. Worked examples (→ tests)

Members in order: **Me, Ana, Rafi, Sam, Tia**. Me paid unless stated.

### E1 — Equal
Dinner 1200, Me/Ana/Rafi/Sam. → **300 each.**

### E2 — "I'll give more"
Dinner 1200, 4 people, Me fixed 600.
`R = 1200 − 600 = 600`, pool Ana/Rafi/Sam → **Me 600, others 200 each.**

### E3 — In the group but not sharing
Dinner 1200, 4 people, Sam excluded. → **Me/Ana/Rafi 400, Sam 0.**

### E4 — Different amount
Dinner 1200, 4 people, Ana fixed 150 (just coffee).
`R = 1050`, pool Me/Rafi/Sam → **Ana 150, others 350 each.**

### E5 — Someone pays for someone
Dinner 1200, 4 people, Sam covered by Rafi.
Shares 300 each. Responsibility: **Me 300, Ana 300, Rafi 600 (Rafi 300 + Sam 300), Sam 0 — "Covered by Rafi".**
With IOU on: Sam → Rafi 300.

### E6 — Everything at once
Dinner 2000, all 5. Me fixed 600, Tia excluded, Ana extra "Cocktail" 200, Sam covered by Rafi.
- `E = 200`, `F = 600`, `R = 2000 − 200 − 600 = 1200`, pool Ana/Rafi/Sam → 400 each.
- Shares: Me 600, Ana 400 + 200 = 600, Rafi 400, Sam 400, Tia 0. Σ = 2000 ✓
- Responsibility: Me 600, Ana 600, **Rafi 800**, Sam 0, Tia 0.
- Settlement: Ana → Me 600, Rafi → Me 800.

### E7 — Weights
Pizza 1000, Me 1×, Ana 1×, Rafi 2×. → **Me 250, Ana 250, Rafi 500.**

### E8 — Rounding
1000.00 among Me/Ana/Rafi, `u = 1` (0.01): 100000 / 3 = 33333 r1, tie → payer.
→ **Me 333.34, Ana 333.33, Rafi 333.33.**
Same with `u = 1000` (10): 100 units / 3 = 33 r1 → **Me 340, Ana 330, Rafi 330.**
1005 with `u = 1000`: units 100, residue 5 → **Me 345, Ana 330, Rafi 330.**

### E9 — Fixed for the whole night
Dinner 1200 (4 equal, 300 each), Cab 400 (4 equal, 100 each) → 400 each, total 1600.
- Ana `fixedForHangout(250)`: `delta = 150` spread over Me/Rafi/Sam (equal totals) → **Ana 250, others 450.** Σ = 1600 ✓
- Ana `fixedForHangout(700)`: `delta = −300` → **Ana 700, others 300.** Σ = 1600 ✓

### E10 — Two payers, simplified
Dinner 1200 paid by Me, Cab 400 paid by Ana, all 4 equal on both. Everyone is responsible for 400.
- Net: Me +800, Ana 0, Rafi −400, Sam −400.
- Transfers: **Rafi → Me 400, Sam → Me 400.** (Ana's cab and dinner cancel out.)

### E11 — Edit after someone paid
From E10, Rafi pays 400 (checked off). Then Dinner is edited to 1320 → 330 each, everyone responsible for 430.
- Net before payments: Me +890, Ana −30, Rafi −430, Sam −430. After Rafi's 400: Me +490, Rafi −30.
- Transfers: **Sam → Me 430, Ana → Me 30, Rafi → Me 30** (Rafi shows "paid 400, owes 30 more"). Σ = 490 ✓

### E12 — Coverage chain and cycle
A covers B, B covers C → A is responsible for A + B + C. A covers B and B covers A → error `coverageCycle`.

### E13 — Errors
- Dinner 1000, Ana fixed 600, Rafi fixed 500 → `overAllocated(by: 100)`.
- Dinner 1000, Me/Ana, both fixed 400 → `R = 200`, pool empty → `nothingLeftToSplit(200)`.

## 10. Property tests

For random valid inputs:
- `Σ shares == T` per expense, `Σ responsibility == Σ totals` per hangout.
- `Σ net == 0` after payments.
- Without rounding, any two pool members with equal weight differ by at most 1 minor unit.
- Same input → same output (no dictionary-order or set-order dependence).

## 11. Receipts

Turns the lines of a scanned receipt into `extra` rules (`ReceiptSplit`). Each line has a printed price and who had it.

1. Ignore lines of 0. `I = Σ printed prices`, `T` = what was actually paid.
2. **Tax, tip and discounts follow what you had.** Scale every line so they add up to `T`: `line · T / I`, floored to the minor unit, with the units left over going one each to the largest fractions (ties: earlier line).
3. A line someone had is divided equally among the people who had it, to the minor unit (leftovers: member order). Each part becomes an `extra` for that person.
4. Lines nobody claimed make no rule. They stay in the remainder, which §3 splits equally among everyone.

If every line is claimed the extras add up to exactly `T`, so nobody pays for something they didn't have.

**Linked items** (`ReceiptSplit.rules`). Since 0.19.0 a scanned expense stores who had each line, not the extras; since 0.20.0 so does one with items typed in by hand. The extras are worked out from the lines every time, so fixing a price, who had it, or the total moves everyone's share.
- What was set by hand wins: `T` above is the total minus the expense's fixed amounts and hand-made extras.
- Someone with a fixed amount pays exactly that. What they had counts as unclaimed, and so does a line of someone who isn't sharing the expense.
- Expenses scanned earlier have stored extras instead. They keep those, and their items change nothing.

### E14 — A receipt
Paid 1200 for lines of 1000 (Steak 600 Ana, Pizza 300 Me and Rafi, Water 100 everyone), 4 people.
Scaled: 720, 360, 120. → **Ana 720 + 30 = 750, Me 180 + 30 = 210, Rafi 210, Sam 30.** Σ = 1200 ✓

### E15 — Two people put in
Dinner 1200, 4 people. Ana put in 500, Me the rest (700). Shares 300 each.
Net: Me +400, Ana +200, Rafi −300, Sam −300.
- Simplified: Rafi → Me 300, Sam → Ana 200, Sam → Me 100.
- Direct: Rafi and Sam each → Me 200 and → Ana 100.

### E16 — A price fixed later
Paid 99 for lines of 90 (Steak 60 Ana, Salad 30 everyone), 3 people, Me paid.
Scaled: 66, 33. → **Ana 66 + 11 = 77, Me 11, Rafi 11.**
The steak was really 50, so the lines are 80. Scaled: 61.88, 37.12. → **Ana 61.88 + 12.37 = 74.25, Me 12.38, Rafi 12.37.** Σ = 99 ✓

## 12. Bills in another currency

A bill can be printed in another currency than the hangout's: CHF on a trip that's kept in USD. Two facts are stored: the printed total `B` in the bill's currency, and what it came to, `T`, in the hangout's. **`T` is the expense's total in every other section.** Balances, settling up, fixed amounts, hand-made extras and what several payers put in are always in the hangout's currency.

1. The rate is `T / B`, worked out when it's needed and never stored. Typing a rate `r` gives `T = B · r`, rounded once, half away from zero, to the hangout's minor unit. Typing what the bank charged gives `T` directly, fees included.
2. Items stay as they were printed, in the bill's currency. §11 already scales them until they add up to `T`, so they need no conversion of their own, and the parts add up to `T` to the last minor unit.
3. Changing `B` later keeps the rate, unless `T` was typed.
4. A rate must be above zero, and so must `T`.

### E17 — Francs on a dollar trip
Printed CHF 54.50, charged USD 61.04 (1 CHF = 1.12 USD). Me and Ana, Me paid. Latte 9.00 both, Gloki 5.00 Me, Schnitzel 22.00 Ana, Spätzli 18.50 both.
In USD: 10.08, 5.60, 24.64, 20.72. → **Me 5.04 + 5.60 + 10.36 = 21.00, Ana 5.04 + 24.64 + 10.36 = 40.04.** Σ = 61.04 ✓

### E18 — A currency without cents
Printed JPY 3000, 1 JPY = 0.0067 USD. → **T = 20.10 USD.** The other way, USD 20.10 at 149.25 JPY is 2999.925 → **T = 3000 JPY.**
