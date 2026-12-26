# Architecture

## 1. Stack

| Concern | Choice | Why |
|---|---|---|
| Language | Swift 6 (strict concurrency) | Current, safe |
| UI | SwiftUI | Clean declarative UI, easy to restyle when the design arrives |
| State | Observation (`@Observable`) | Simple, no Combine boilerplate |
| Persistence | SwiftData (on-device) | Native, light, CloudKit-ready later |
| Split maths | `SplitKit` local Swift package, pure Swift | Testable without the app or a simulator |
| Tests | Swift Testing (`@Test`) for SplitKit + view models; XCUITest for 2–3 key flows | |
| Min iOS | iOS 18 (revisit when the design is final) | SwiftData + Observation are mature |
| Dependencies | None third-party | Small app, nothing to maintain |

## 2. Layers

```
┌────────────────────────────────────────────────────────┐
│  Features/      SwiftUI screens, and form state        │  ← styled only via DesignSystem
│     │ call                                             │
│  Services/      use cases: save an expense, check off… │  ← no SwiftUI
│     │                      │                           │
│  Persistence/              Packages/SplitKit           │
│  SwiftData @Model  ─► SplitInputMapper ─► the maths    │  ← the engine never sees SwiftData
└────────────────────────────────────────────────────────┘
   Widget/ reads one small file the app writes. server/ is optional and separate.
```

Rules:
1. **SplitKit imports nothing but Foundation.** Input → output, no side effects.
2. **Nothing derived is stored.** Shares, balances and transfers are always computed. Only *facts* are saved: who paid what, the exceptions, what was paid back.
3. **Screens never touch `ModelContext`**: they go through a service from `AppServices`, so the logic can be tested without a screen. Reading lists with `@Query` is fine.
4. **Screens never hard-code colours, fonts or spacing**: only `DesignSystem`.
5. **`Services/` and `Persistence/` don't import SwiftUI**, so they run in the Mac test script.

## 3. Folders

```
App/                 ReceiptApp (@main), AppServices (one of each service), RootView (the tabs), Router, Notifier, LockWindow
Features/            one folder per screen: Hangouts (home), HangoutDetail, ExpenseEditor, Rules, Breakdown, Settle,
                     Scan, Picks, WhoPays, Spending, People, Share, Activity, Settings
Services/            HangoutService, PeopleService, LedgerService (balances with everyone), SpendingService,
                     ReceiptReader + ReceiptParser (photo → text → items), MailService, BackupService, AppLock,
                     WidgetService, Export/ImportService, MoneyFormatter…
Persistence/         Models/ (what's stored), Mappers/, Schema.swift (current version), SchemaV1–V6 (frozen)
DesignSystem/        Tokens.swift (colours, type, spacing) and Components/
Packages/SplitKit/   the split engine: RuleBook (checks rules) → ExpenseSplitter (one bill) → HangoutCalculator
                     (the night) → Settlement (who pays whom); ReceiptSplit for scanned items
Widget/              the Home Screen widget
server/              the email and link service, and the page where friends pick (Cloudflare Worker)
ReceiptTests/        services, screen logic, storage and upgrades; ReceiptUITests/ taps through the app
```

## 4. SplitKit API (sketch)

```swift
public struct Money: Hashable, Comparable, Sendable { public var minor: Int64 }

public enum Rule: Hashable, Sendable {
    case excluded(MemberID)
    case fixed(MemberID, Money)
    case fixedForHangout(MemberID, Money)
    case extra(MemberID, title: String, Money)
    case weight(MemberID, hundredths: Int)
    case coveredBy(MemberID, coverer: MemberID, trackIOU: Bool)
}

public struct HangoutInput: Sendable {
    public var members: [MemberID]          // ordered
    public var roundingUnit: Int64
    public var rules: [Rule]                // hangout scope
    public var expenses: [ExpenseInput]
    public var payments: [PaymentInput]
}

public struct HangoutResult: Sendable {
    public var expenseShares: [ExpenseID: [MemberID: Money]]
    public var totals: [MemberID: Money]             // before coverage
    public var responsibility: [MemberID: Money]     // after coverage
    public var paid: [MemberID: Money]
    public var explanations: [MemberID: [ExplanationLine]]
    public var net: [MemberID: Money]
    public var transfers: [Transfer]                 // from, to, amount
    public var ious: [Transfer]
    public var warnings: [SplitWarning]
}

public enum SplitEngine {
    public static func calculate(_ input: HangoutInput,
                                 style: SettlementStyle = .simplified)
        throws(SplitError) -> HangoutResult
}
```

A single entry point, `SplitEngine.calculate`, keeps view models trivial: map → calculate → render. (Not named `SplitKit`: a type with the same name as its module breaks qualified names like `SplitKit.Money`.)

## 5. Data flow examples

**Adding an expense:** `ExpenseEditorModel` holds what's typed → on every edit it makes an `ExpenseDraft` and asks `HangoutService.preview`, which maps the hangout to `HangoutInput` and runs the engine → the screen shows live shares or what's wrong → Save goes through `HangoutService.save`, which refuses anything the engine can't calculate.

**Checking off Ana:** `SettleView` → `HangoutService.checkOff` inserts one `Payment` equal to her transfer → SwiftData says something changed → the screen calculates again → her row moves to Paid. No "paid" flag is ever stored.

**Balances with everyone:** `LedgerService` calculates every hangout and adds up what's between you and each person, per currency. Fine at personal scale (hundreds of hangouts).

**Scanning:** `ReceiptReader` finds text in each photo several ways → `ReceiptStitcher` makes one receipt of them → `ReceiptParser` makes items → if they don't add up, the on-device model tries (`ReceiptHelper`) → it also fixes spelling → `ReceiptChecker` keeps only what the receipt confirms and turns the rest into questions → you check it → it becomes an ordinary expense.

## 6. Persistence

- SwiftData with a `VersionedSchema` from day one, so later schema changes migrate cleanly.
- **Rules are stored as a flat `RuleRecord` model** (`kind` string + optional fields), not a Codable enum with associated values: easier to query and migrate. Mappers turn them into `SplitKit.Rule`.
- To keep **iCloud sync** (CloudKit) possible later: every attribute optional or defaulted, no `@Attribute(.unique)`, all relationships optional. Follow this from the start.
- Deleting a Person who appears in past hangouts: **archive** (hidden from pickers) instead of deleting, so history stays intact.

## 7. Design system

`Tokens.swift` holds every colour, font, space and size (`Theme`); `Components/` holds the pieces screens are made of. Colour means money: blue is owed to you, orange is what you owe. See [DESIGN.md](DESIGN.md).

## 8. Testing strategy

| Layer | What | Target |
|---|---|---|
| SplitKit | Every worked example in SPLIT_RULES §9, error cases, property tests | ~100% line coverage |
| Services | Check-off/uncheck, edit after payment, archiving people (in-memory `ModelContainer`) | Main paths |
| View models | Draft validation, live preview | Main paths |
| UI tests | New hangout → equal split → check off; exception flow (fixed + covered) | 2–3 flows |

## 9. Email service
Optional, in `server/` (Cloudflare Worker with one SQLite Durable Object; see its README). The phone stays
the source of truth: `MailService` sends one payment at a time, reads back states, and turns a confirmed
request into a `Payment` with the same id. The connection key is in the Keychain.

It also has a page per bill where friends tick what they had. The bill's id is the expense's id, and each item's id is
made from what's printed (`BillPicks.ids`), because saving a bill makes new `ExpenseItem`s. So the app needs no list of
what it sent, and answers survive a fix to another item. What comes back is only a suggestion (`BillPicks.who`: your word,
then the person's answer, then what the bill said) until `PicksModel.use()` saves it like any other edit.

## 10. Later-phase architecture notes

- **iCloud sync:** switch `ModelConfiguration` to `cloudKitDatabase: .automatic`. Possible only if §6 rules are kept, and with a paid Apple account.
- **Identity:** `APP_BUNDLE_ID` in `project.yml` decides which app this is on a phone. The store, the shared folder and the Keychain entry all belong to it.
