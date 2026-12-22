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
┌──────────────────────────────────────────────┐
│  UI (SwiftUI Views)            Features/*     │  ← styled only via DesignSystem
│     │ reads/writes                            │
│  View models (@Observable)                    │  ← screen state, validation messages
│     │ calls                                   │
│  Services  HangoutService / PeopleService     │  ← use cases: add expense, check off…
│     │                 │                       │
│  Persistence          SplitKit (pure)         │
│  SwiftData @Model  ─► mappers ─► value inputs │  ← engine never sees SwiftData
└──────────────────────────────────────────────┘
```

Rules:
1. **SplitKit has no imports beyond Foundation.** No SwiftUI, no SwiftData. Input → output, no side effects.
2. **Nothing derived is stored.** Shares, balances and transfers are always computed from expenses, rules and payments. Only *facts* are saved (who paid what, what was paid back).
3. **Views never touch `ModelContext` directly**: they go through a service, so the logic stays testable.
4. **Views never hard-code colours, fonts or spacing**: only `DesignSystem` tokens. Then your design is one module to change.

## 3. Folder layout

```
Kitty/
├── Kitty.xcodeproj
├── App/
│   ├── KittyApp.swift              @main, ModelContainer, root TabView
│   └── AppEnvironment.swift        service wiring
├── Features/
│   ├── Hangouts/                   home list, new hangout
│   ├── HangoutDetail/              members, expenses, per-person totals
│   ├── ExpenseEditor/              amount, calculator, payer, participants
│   ├── Rules/                      member rule sheet
│   ├── Breakdown/                  explanation lines for one person
│   ├── Settle/                     transfers, check-off, partial payments, share text
│   ├── People/                     friends, groups, cross-hangout balances
│   └── Settings/
├── Services/
│   ├── HangoutService.swift
│   ├── PeopleService.swift
│   ├── SummaryFormatter.swift      share-sheet text
│   └── MoneyFormatter.swift        Money ↔ localized string, Decimal parsing
├── Persistence/
│   ├── Models/                     SwiftData @Model classes (see DATA_MODEL.md)
│   ├── Mappers/                    @Model → SplitKit inputs
│   └── Schema.swift                VersionedSchema + migration plan
├── DesignSystem/
│   ├── Tokens.swift                colours, type, spacing, radii (placeholders)
│   └── Components/                 AmountText, PersonChip, CheckRow, Card…
├── Resources/                      Assets, Localizable.xcstrings
├── Packages/
│   └── SplitKit/
│       ├── Package.swift
│       ├── Sources/SplitKit/
│       │   ├── Money.swift
│       │   ├── Rule.swift
│       │   ├── ExpenseSplitter.swift     §3 of SPLIT_RULES
│       │   ├── HangoutCalculator.swift   §4
│       │   ├── WeightedSplit.swift       §5
│       │   ├── Settlement.swift          §6
│       │   ├── Explanation.swift         §7
│       │   └── Validation.swift          §8
│       └── Tests/SplitKitTests/
│           ├── WorkedExamplesTests.swift  E1–E13
│           └── PropertyTests.swift
├── KittyTests/                     view model + service tests
├── KittyUITests/
└── docs/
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

**Adding an expense:** ExpenseEditorViewModel holds a draft → on every edit it maps the draft + existing hangout to `HangoutInput` and calls `calculate` → shows live shares or the validation error inline → Save goes through `HangoutService.save(expense:)` (only allowed when `calculate` doesn't throw).

**Check off Ana:** SettleViewModel → `HangoutService.checkOff(member:)` → inserts `Payment`s equal to Ana's current transfers → SwiftData change → view recomputes → Ana's row shows paid.

**People tab balances:** `PeopleService` runs `calculate` over each open hangout containing the person and sums their `net`. Fine at personal scale (hundreds of hangouts). Cache per hangout keyed by its `updatedAt` if it ever gets slow.

## 6. Persistence

- SwiftData with a `VersionedSchema` from day one, so later schema changes migrate cleanly.
- **Rules are stored as a flat `RuleRecord` model** (`kind` string + optional fields), not a Codable enum with associated values: easier to query and migrate. Mappers turn them into `SplitKit.Rule`.
- To keep **iCloud sync** (CloudKit) possible later: every attribute optional or defaulted, no `@Attribute(.unique)`, all relationships optional. Follow this from the start.
- Deleting a Person who appears in past hangouts: **archive** (hidden from pickers) instead of deleting, so history stays intact.

## 7. Design system boundary

You'll provide the visual design later. Until then `Tokens.swift` holds neutral placeholders:

```swift
enum Theme {
    enum Color { static let background, surface, textPrimary, textSecondary, accent, positive, negative }
    enum Font  { static let largeTitle, title, body, amount, caption }   // amount = monospaced digits
    enum Space { static let xs = 4.0, s = 8.0, m = 16.0, l = 24.0, xl = 32.0 }
    enum Radius { static let card = 16.0, chip = 999.0 }
}
```

Features use only components from `DesignSystem/Components`. When the design arrives, it's applied in `Tokens.swift` and the components; screens shouldn't need changes beyond layout.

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

## 10. Later-phase architecture notes

- **iCloud sync:** switch `ModelConfiguration` to `cloudKitDatabase: .automatic`. Possible only if §6 rules are kept.
- **Receipt scanning:** VisionKit `DataScannerViewController` / Vision text recognition → parse lines into extra items.
- **Widgets:** "You're owed 2,400" widget via App Group + shared SwiftData store.
- **Multi-payer per expense:** `Expense.payer` becomes `[PayerShare]`. SplitKit already nets by member, so only `paid` in §6 changes.
