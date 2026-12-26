import Foundation
import Observation
import SplitKit

/// The expense being added or edited, with a live preview of everyone's share.
@MainActor
@Observable
final class ExpenseEditorModel {
    let hangout: Hangout
    let expense: Expense?
    /// The hangout's currency: shares, who paid what, and fixed amounts.
    let formatter: MoneyFormatter
    /// The bill's own currency, which is nearly always the same: its total, tax and tip, and items.
    var billFormatter: MoneyFormatter { cost.formatter }
    private(set) var cost: BillCost
    private let service: HangoutService
    private let draftID: UUID

    var title: String
    var amountText: String {
        didSet {
            if !usesCalculator { noteTyped(amountText) }
            cost.setBill(billAmount)
        }
    }
    private(set) var payerID: UUID
    /// Others who put in. An empty text means an even part of what's left.
    private(set) var coPayerTexts: [UUID: String] = [:]
    /// Lets you pick more than one payer.
    private(set) var paysTogether = false
    var participantIDs: Set<UUID>
    /// Exceptions per person. Missing = equal split.
    private(set) var memberRules: [UUID: MemberRules]

    /// Work the total out from subtotal + tax + tip.
    var usesCalculator: Bool { didSet { cost.setBill(billAmount) } }
    var subtotalText: String {
        didSet {
            if usesCalculator { noteTyped(subtotalText) }
            cost.setBill(billAmount)
        }
    }
    var taxText: String { didSet { cost.setBill(billAmount) } }
    var tipText: String { didSet { cost.setBill(billAmount) } }

    /// - Parameter payer: who pays a new bill, when that's known already. Otherwise it's you.
    init(hangout: Hangout, expense: Expense?, service: HangoutService, payer: UUID? = nil) {
        self.hangout = hangout
        self.expense = expense
        self.service = service
        self.formatter = hangout.formatter
        self.draftID = expense?.id ?? UUID()
        self.memberRules = service.memberRules(in: expense)
        let cost = expense.map { BillCost(home: hangout.formatter, bill: $0.bill, cost: Money(minor: $0.totalMinor)) } ?? BillCost(home: hangout.formatter)
        self.cost = cost
        let items = (expense?.orderedItems ?? []).map {
            Item(title: $0.title, amountText: cost.formatter.editingString(Money(minor: $0.amountMinor)), members: Set($0.memberIDs))
        }
        self.items = items
        self.hadItems = !items.isEmpty
        let receipt = expense.flatMap { expense in (hangout.receipts ?? []).first { $0.expenseID == expense.id } }
        self.receipt = receipt
        self.isOldScan = expense?.itemsDecide != true && (receipt != nil || !items.isEmpty)

        let members = hangout.orderedPeople
        if let expense {
            title = expense.title
            amountText = cost.formatter.editingString(expense.bill?.total ?? Money(minor: expense.totalMinor))
            payerID = expense.payerID
            coPayerTexts = expense.coPayers.mapValues { hangout.formatter.editingString(Money(minor: $0)) }
            paysTogether = !expense.coPayers.isEmpty
            participantIDs = expense.participantIDs.isEmpty ? Set(members.map(\.id)) : Set(expense.participantIDs)
        } else {
            title = ""
            amountText = ""
            payerID = (members.first { $0.id == payer } ?? members.first(where: \.isMe) ?? members.first)?.id ?? UUID()
            participantIDs = Set(members.map(\.id))
        }

        if let subtotal = expense?.subtotalMinor {
            usesCalculator = true
            subtotalText = cost.formatter.editingString(Money(minor: subtotal))
            taxText = expense?.taxBasisPoints.map { BillCalculator.percentText($0) } ?? ""
            tipText = expense?.tipBasisPoints.map { BillCalculator.percentText($0) } ?? ""
        } else {
            usesCalculator = false
            subtotalText = ""
            taxText = ""
            tipText = ""
        }
    }

    var isNew: Bool { expense == nil }
    var members: [Person] { hangout.orderedPeople }

    // MARK: Amount

    var calculatorInputs: BillCalculator.Inputs? {
        guard usesCalculator,
              let subtotal = billFormatter.money(from: subtotalText), subtotal.isPositive,
              let tax = BillCalculator.basisPoints(from: taxText),
              let tip = BillCalculator.basisPoints(from: tipText)
        else { return nil }
        return BillCalculator.Inputs(subtotal: subtotal, taxBasisPoints: tax, tipBasisPoints: tip)
    }

    /// What's on the bill, in its own currency.
    var billAmount: Money? {
        if usesCalculator { return calculatorInputs?.total }
        guard let money = billFormatter.money(from: amountText), money.isPositive else { return nil }
        return money
    }

    /// What it came to in the hangout's currency. This is what's split.
    var amount: Money? { cost.isForeign ? cost.cost : billAmount }

    /// Keeps what's typed: 54.50 stays 54.50, whatever it's in.
    func setCurrency(_ code: String) {
        guard code != cost.currencyCode else { return }
        cost.setCurrency(code, rate: service.lastRate(from: code, in: hangout), bill: nil)
        fillTotal()
        cost.setBill(billAmount)
    }

    func typeRate(_ text: String) { cost.typeRate(text) }
    func typeCost(_ text: String) { cost.typeCost(text) }

    /// Worth offering first when picking a currency.
    var likelyCurrencies: [String] { [formatter.currencyCode] + service.otherCurrencies(in: hangout) }

    /// Switching the calculator on starts it from the typed amount, and off keeps its total.
    func setUsesCalculator(_ on: Bool) {
        if on, subtotalText.isEmpty { subtotalText = amountText }
        if !on, let total = calculatorInputs?.total { amountText = billFormatter.editingString(total) }
        usesCalculator = on
        if on { fillTotal() } else if amountText != filledTotal { filledTotal = nil }
    }

    // MARK: Receipt items

    /// An item while it's being fixed: the price is text until it's saved.
    struct Item: Identifiable, Equatable {
        var id = UUID()
        var title: String
        var amountText: String
        /// Who had it. Empty = everyone.
        var members: Set<UUID> = []

        fileprivate var name: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
        /// Added but never filled in.
        fileprivate var isBlank: Bool { name.isEmpty && amountText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// What was on the receipt, or typed in. On a new expense the total follows it until you type your own.
    var items: [Item] {
        didSet {
            if isNew && (usesCalculator ? subtotalText : amountText).isEmpty { filledTotal = "" }
            fillTotal()
        }
    }
    /// The amount the items filled in. Nil once it's yours: typed, or saved before.
    private var filledTotal: String?

    private func fillTotal() {
        let sum = filledItems.compactMap(price).sum()
        // An emptied price, or the last item taken away, leaves the amount as it was.
        guard filledTotal != nil, sum.isPositive else { return }
        let text = billFormatter.editingString(sum)
        filledTotal = text
        if usesCalculator { subtotalText = text } else { amountText = text }
    }

    private func noteTyped(_ text: String) {
        if text != filledTotal { filledTotal = nil }
    }

    private let hadItems: Bool
    /// The scan this expense came from, if its photo and text are still kept.
    private let receipt: ReceiptRecord?

    /// Scanned before items were linked: people's parts are stored as rules, so its items may never decide too.
    private let isOldScan: Bool

    /// Who had what decides the shares.
    var itemsDecide: Bool { !isOldScan && (receipt != nil || !items.isEmpty) }

    var showsItems: Bool { hadItems || receipt != nil || !items.isEmpty }
    /// An expense typed in by hand, which can get a list too.
    var canStartItems: Bool { !showsItems }
    var isScanned: Bool { receipt != nil }
    var receiptPhoto: Data? { receipt?.photo }

    @discardableResult
    func addItem() -> UUID {
        let item = Item(title: "", amountText: "")
        items.append(item)
        return item.id
    }

    func removeItem(_ id: UUID) { items.removeAll { $0.id == id } }

    func price(of item: Item) -> Money? {
        billFormatter.money(from: item.amountText).flatMap { $0.isPositive ? $0 : nil }
    }

    private var filledItems: [Item] { items.filter { !$0.isBlank } }

    /// Kept apart from `problem`, so the split still shows while an item is half typed.
    var itemsProblem: String? {
        filledItems.contains { price(of: $0) == nil } ? String(localized: "An item needs a price above zero.") : nil
    }

    /// The list to save. `HangoutService` compares it with what's saved now and leaves that alone when it's the same.
    /// Nil for expenses without a list.
    private var itemDrafts: [ItemDraft]? {
        guard showsItems else { return nil }
        return filledItems.compactMap { item in
            price(of: item).map {
                ItemDraft(title: item.name.isEmpty ? String(localized: "Item") : item.name, amount: $0,
                          memberIDs: members.map(\.id).filter(item.members.contains))
            }
        }
    }

    /// "Maya, Leo". Nil for everyone.
    func who(had item: Item) -> String? {
        let names = members.filter { item.members.contains($0.id) }.map(\.displayName)
        return names.isEmpty ? nil : names.joined(separator: ", ")
    }

    /// What someone had, with its part of the tax and tip.
    func receiptItems(of person: UUID) -> [MemberRules.Extra] {
        guard itemsDecide, let draft else { return [] }
        return service.itemRules(draft, in: hangout).compactMap { rule in
            if case .extra(let member, let title, let amount) = rule, member.rawValue == person { .init(title: title, amount: amount) } else { nil }
        }
    }

    /// In the bill's currency: what the total has that the items don't: tax and tip, or a discount when it's negative.
    /// Follows what you type. Nil without a list, without a total, or when there's no difference.
    var besidesItems: Money? {
        guard !filledItems.isEmpty, let billAmount else { return nil }
        let rest = billAmount - filledItems.compactMap(price).sum()
        return rest.isZero ? nil : rest
    }

    // MARK: Payers

    func pays(_ person: Person) -> Bool { person.id == payerID || coPayerTexts[person.id] != nil }

    /// Everyone who put in, the one paying the rest last.
    var payers: [Person] {
        members.filter { coPayerTexts[$0.id] != nil } + members.filter { $0.id == payerID }
    }

    /// With one payer, picks who. Together, adds or removes someone; the last one can't be removed.
    func tapPayer(_ person: Person) {
        guard paysTogether else {
            payerID = person.id
            return
        }
        if coPayerTexts[person.id] != nil {
            coPayerTexts[person.id] = nil
        } else if person.id != payerID {
            coPayerTexts[person.id] = ""
        } else if let next = members.first(where: { coPayerTexts[$0.id] != nil }) {
            payerID = next.id
            coPayerTexts[next.id] = nil
        }
    }

    func setPaysTogether(_ on: Bool) {
        paysTogether = on
        if !on { coPayerTexts = [:] }
    }

    func setCoPayment(_ text: String, for person: UUID) { coPayerTexts[person] = text }

    /// What the others put in. Untouched ones pay an even part of what the typed ones leave.
    /// Nil when something typed isn't an amount.
    var coPayers: [UUID: Money]? {
        guard let amount else { return [:] }
        let others = members.map(\.id).filter { coPayerTexts[$0] != nil }
        var result: [UUID: Money] = [:]
        for id in others where !coPayerTexts[id]!.isEmpty {
            guard let money = formatter.money(from: coPayerTexts[id]!), !money.isNegative else { return nil }
            result[id] = money
        }
        let even = others.filter { result[$0] == nil }
        let left = max(.zero, amount - result.values.sum())
        // The payer comes first, so they take an odd cent.
        let parts = ReceiptSplit.share(left.minor, by: Array(repeating: 1, count: even.count + 1))
        for (id, part) in zip(even, parts.dropFirst()) { result[id] = Money(minor: part) }
        return result
    }

    /// What's left for `payerID`. Negative when the others put in too much.
    var payerRest: Money { (amount ?? .zero) - (coPayers ?? [:]).values.sum() }

    // MARK: Rules

    func rules(for person: UUID) -> MemberRules { memberRules[person] ?? MemberRules() }

    func setRules(_ rules: MemberRules, for person: UUID) {
        memberRules[person] = rules.isDefault ? nil : rules
    }

    func ruleSummary(for person: UUID) -> String? {
        var all = rules(for: person)
        all.extras = receiptItems(of: person) + all.extras
        return RuleText(hangout: hangout).summary(all, scope: .expense)
    }

    // MARK: Preview

    var draft: ExpenseDraft? {
        guard let amount, !participantIDs.isEmpty, coPayers != nil else { return nil }
        return ExpenseDraft(
            id: draftID,
            title: title,
            total: amount,
            bill: cost.foreignBill,
            payerID: payerID,
            coPayers: coPayers ?? [:],
            participantIDs: participantIDs,
            memberRules: memberRules,
            calculator: usesCalculator ? calculatorInputs : nil,
            items: itemDrafts,
            itemsDecide: itemsDecide && (isScanned || !filledItems.isEmpty)
        )
    }

    var preview: Result<HangoutResult, SplitError>? {
        draft.map { service.preview($0, in: hangout) }
    }

    /// This person's part of this expense, before anyone covers them.
    func share(for person: UUID) -> Money {
        guard case .success(let result) = preview else { return .zero }
        return result.expenseShares[ExpenseID(draftID)]?[MemberID(person)] ?? .zero
    }

    /// Why it can't be saved yet, if it can't.
    var problem: String? {
        if usesCalculator {
            if !subtotalText.isEmpty && (billFormatter.money(from: subtotalText)?.isPositive != true) {
                return String(localized: "Enter a subtotal above zero.")
            }
            if BillCalculator.basisPoints(from: taxText) == nil || BillCalculator.basisPoints(from: tipText) == nil {
                return String(localized: "Tax and tip are percentages, like 7.5.")
            }
        } else if !amountText.isEmpty && billAmount == nil {
            return String(localized: "Enter an amount above zero.")
        }
        if billAmount != nil && amount == nil { return String(localized: "Enter the rate, or what it came to in \(formatter.currencyCode).") }
        if amount != nil && coPayers == nil { return String(localized: "Check what everyone put in.") }
        if participantIDs.isEmpty { return String(localized: "Pick at least one person to share this.") }
        if case .failure(let error) = preview { return SplitErrorText.message(for: error, in: hangout) }
        return nil
    }

    var canSave: Bool { draft != nil && problem == nil && itemsProblem == nil }

    /// The save button's words: what will be saved, or what's still missing.
    var saveLabel: String {
        if canSave, let amount { return String(localized: "Save \(formatter.string(amount))") }
        if billAmount == nil { return String(localized: "Enter an amount") }
        if amount == nil { return String(localized: "What was it in \(formatter.currencyCode)?") }
        if participantIDs.isEmpty { return String(localized: "Pick who shares this") }
        return itemsProblem != nil && problem == nil ? String(localized: "Check the items") : String(localized: "Check the split")
    }

    /// Quick names for a new expense, until one is typed.
    var titleSuggestions: [String] {
        guard isNew, title.isEmpty else { return [] }
        return [String(localized: "Dinner"), String(localized: "Coffee"), String(localized: "Cab"),
                String(localized: "Groceries"), String(localized: "Tickets")]
    }

    // MARK: People

    var allSelected: Bool { participantIDs.count == members.count }

    func toggle(_ person: Person) {
        if participantIDs.contains(person.id) { participantIDs.remove(person.id) } else { participantIDs.insert(person.id) }
    }

    func selectAll() {
        participantIDs = allSelected ? [] : Set(members.map(\.id))
    }

    // MARK: Saving

    func save() throws {
        guard let draft else { throw ServiceError.invalidAmount }
        try service.save(draft, in: hangout)
    }

    func delete() throws {
        guard let expense else { return }
        try service.delete(expense)
    }
}
