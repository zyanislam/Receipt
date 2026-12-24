# Data Model

SwiftData models, defined in `Persistence/` (nested in the current schema version). Only facts are stored; shares, balances and transfers are computed (see [ARCHITECTURE.md](ARCHITECTURE.md) §2).

```
Person ──< Membership >── Hangout ──< Expense ──< RuleRecord (scope: expense)
  │                          │  └──< RuleRecord (scope: hangout)
  │                          └──< Payment
  └──< GroupMembership >── FriendGroup
```

## Person
| Field | Type | Notes |
|---|---|---|
| id | UUID | |
| name | String | |
| emoji / colorSeed | String? / Int | Avatar without photos |
| email | String? | For payment emails. Since schema version 2 |
| photo | Data? | A 400 × 400 JPEG, or their initial. Since schema version 3 |
| isMe | Bool | Exactly one |
| isArchived | Bool | Hidden from pickers, kept for history |
| createdAt | Date | |

## FriendGroup
| Field | Type | Notes |
|---|---|---|
| id, name | UUID, String | "Uni gang" |
| members | [GroupMembership] | Ordered |

## Hangout
| Field | Type | Notes |
|---|---|---|
| id | UUID | |
| title | String | Default "Hangout · 21 Dec" |
| date | Date | |
| currencyCode | String | ISO 4217 |
| roundingUnitMinor | Int64 | See SPLIT_RULES §1 |
| settlementStyle | String | `simplified` / `direct` |
| note | String? | |
| memberships | [Membership] | Ordered: order is the engine's tie-break order |
| expenses | [Expense] | |
| rules | [RuleRecord] | Hangout scope |
| payments | [Payment] | |
| isArchived | Bool | |
| createdAt / updatedAt | Date | `updatedAt` also used as a cache key |

## Membership
| Field | Type | Notes |
|---|---|---|
| person | Person | |
| hangout | Hangout | |
| sortIndex | Int | |

## Expense
| Field | Type | Notes |
|---|---|---|
| id | UUID | |
| title | String | "Dinner" |
| totalMinor | Int64 | Final amount, tax/tip included |
| subtotalMinor / taxBasisPoints / tipBasisPoints | Int64? / Int? / Int? | Only to remember the calculator inputs (1250 = 12.5%) |
| billCurrencyCode / billTotalMinor | String? / Int64? | The printed total, when the bill was in another currency (SPLIT_RULES.md §12). Both or neither. Items and calculator inputs are then in that currency; `totalMinor` stays in the hangout's. The rate is never stored. Since schema version 8 |
| payerID | UUID | Person id. Default: Me. Pays whatever the others didn't |
| coPayerIDs / coPayerAmounts | [UUID] / [Int64] | What others put in, side by side. Usually empty. Since schema version 5 |
| participantIDs | [UUID] | Members sharing it. Empty = everyone |
| rules | [RuleRecord] | Expense scope |
| items | [ExpenseItem] | What was on the receipt: title, amountMinor (as printed, before tax and tip), sortIndex, and memberIDs (who had it, empty = everyone; since version 7). Since schema version 6 |
| itemsDecide | Bool | Shares follow who had what (SPLIT_RULES.md §11). False for scans before 0.19.0. Since schema version 7 |
| sortIndex, createdAt | Int, Date | |

## RuleRecord
Flat so it's easy to query and migrate. Mapped to `SplitKit.Rule`.

| Field | Type | Used by |
|---|---|---|
| id | UUID | |
| kindRaw | String | `excluded`, `fixed`, `fixedForHangout`, `extra`, `weight`, `coveredBy` |
| scopeRaw | String | `hangout` / `expense` |
| memberID | UUID | all |
| amountMinor | Int64? | fixed, fixedForHangout, extra |
| title | String? | extra |
| weightHundredths | Int? | weight |
| covererID | UUID? | coveredBy |
| trackIOU | Bool | coveredBy |

## Payment
| Field | Type | Notes |
|---|---|---|
| id | UUID | |
| fromID / toID | UUID | Members |
| amountMinor | Int64 | |
| kindRaw | String | `settlement` / `iou` |
| method | String? | Cash, bKash, bank… (free text) |
| paidAt | Date | |
| note | String? | |

"Checked off" is not a stored flag. A member counts as paid when payments bring their computed balance to zero.

## Settings (UserDefaults, `AppSettings`)
`settings.currencyCode`, `settings.rounding` (`exact`/`one`/`five`/`ten`, turned into a unit per currency), `settings.settleUpStyle` (`simplified`/`direct`), `settings.paymentInstructions` (added to shared summaries). The hangouts list's filter is `hangouts.unpaidOnly`.

## ReceiptRecord
| Field | Type | Notes |
|---|---|---|
| id | UUID | |
| merchant / text | String | What could be read |
| totalMinor | Int64 | What it said was paid |
| scannedAt | Date | |
| expenseID | UUID? | The expense made from it, if it still exists |
| photo | Data? | JPEG, at most 1600 px, no location. Stored outside the database file |

A keepsake, never used in a calculation. Since schema version 4.

## Export
JSON (`ExportArchive`, version 7: adds who had them): people, groups, hangouts with members, rules, expenses and payments. Amounts in minor units, dates ISO 8601 rounded to the millisecond. Ordered by content (not creation time), so a restored backup exports byte-for-byte the same. `ImportService` reads versions 1 to 7, checks every reference, then merges or replaces. CSV: one row per person per hangout.
