import Foundation
import SplitKit
import SwiftData

/// An expense as the editor holds it, before saving.
struct ExpenseDraft {
    var id: UUID
    var title: String
    /// In the hangout's currency.
    var total: Money
    /// The printed total, when that was in another currency. Items and the calculator are in it too.
    var bill: ForeignBill?
    /// Pays whatever `coPayers` didn't.
    var payerID: UUID
    var coPayers: [UUID: Money] = [:]
    /// Who shares it. All members is saved as "everyone".
    var participantIDs: Set<UUID>
    /// Exceptions for people sharing it. People without an entry split equally.
    var memberRules: [UUID: MemberRules] = [:]
    /// Calculator inputs, when the total came from subtotal + tax + tip.
    var calculator: BillCalculator.Inputs?
    /// What was on the receipt. Nil leaves the saved list alone.
    var items: [ItemDraft]?
    /// Whether who had what decides the shares. Nil keeps what's saved; off for a new expense.
    var itemsDecide: Bool?
}

/// A payment as the payment sheet holds it.
struct PaymentDraft {
    var id = UUID()
    var from: UUID
    var to: UUID
    var amount: Money
    var kind: Payment.Kind = .settlement
    var method = ""
    var note = ""
    var paidAt = Date.now
}

/// One line for the hangouts list.
struct HangoutStatus {
    var total: Money
    /// Members who owe (or owed) money in this hangout.
    var owing: Int
    /// Of those, how many have paid in full.
    var paid: Int
    var hasExpenses: Bool
    var hasError: Bool
    /// Your balance in this hangout. Positive: owed to you. Zero when you're not in it.
    var mine: Money = .zero

    var isSettled: Bool { hasExpenses && !hasError && paid == owing }
}

/// Use cases for hangouts. Views call these instead of touching the store.
@MainActor
final class HangoutService {
    private let context: ModelContext
    let settings: AppSettings

    init(context: ModelContext, settings: AppSettings? = nil) {
        self.context = context
        self.settings = settings ?? .ephemeral()
    }

    func defaultTitle(for date: Date) -> String {
        String(localized: "Hangout · \(date.formatted(.dateTime.day().month(.abbreviated)))")
    }

    // MARK: Hangouts

    /// Creates a hangout with your default currency, rounding and settle-up style.
    /// Members are in the order given, with Me moved first.
    @discardableResult
    func create(title: String, date: Date, people: [Person], currencyCode: String? = nil) throws -> Hangout {
        let currencyCode = currencyCode ?? settings.currencyCode
        guard people.count >= 2 else { throw ServiceError.notEnoughPeople }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let hangout = Hangout(
            title: trimmed.isEmpty ? defaultTitle(for: date) : trimmed,
            date: date,
            currencyCode: currencyCode
        )
        hangout.roundingUnitMinor = settings.rounding.unitMinor(exponent: MoneyFormatter(currencyCode: currencyCode).exponent)
        hangout.settlementStyle = settings.settleUpStyle.rawValue
        context.insert(hangout)
        let ordered = people.filter(\.isMe) + people.filter { !$0.isMe }
        for (index, person) in ordered.enumerated() {
            context.insert(Membership(person: person, hangout: hangout, sortIndex: index))
        }
        try context.save()
        return hangout
    }

    func rename(_ hangout: Hangout, to title: String) throws {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ServiceError.emptyName }
        hangout.title = trimmed
        try touch(hangout)
    }

    /// Changes a hangout's details. The currency can only change before anything is entered,
    /// since amounts are stored in that currency's smallest unit.
    func update(
        _ hangout: Hangout,
        title: String,
        date: Date,
        note: String,
        currencyCode: String,
        rounding: RoundingChoice,
        style: SettleUpStyle
    ) throws {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ServiceError.emptyName }
        if currencyCode != hangout.currencyCode && !canChangeCurrency(of: hangout) {
            throw ServiceError.currencyLocked
        }
        hangout.title = trimmed
        hangout.date = date
        let note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        hangout.note = note.isEmpty ? nil : note
        hangout.currencyCode = currencyCode
        hangout.roundingUnitMinor = rounding.unitMinor(exponent: MoneyFormatter(currencyCode: currencyCode).exponent)
        hangout.settlementStyle = style.rawValue
        try touch(hangout)
    }

    /// Switches how this hangout settles up. Recorded payments stay; what's left is worked out again.
    func setSettleUpStyle(_ style: SettleUpStyle, of hangout: Hangout) throws {
        guard hangout.settlementStyle != style.rawValue else { return }
        hangout.settlementStyle = style.rawValue
        try touch(hangout)
    }

    func canChangeCurrency(of hangout: Hangout) -> Bool {
        (hangout.expenses ?? []).isEmpty && (hangout.payments ?? []).isEmpty
    }

    func delete(_ hangout: Hangout) throws {
        context.delete(hangout)
        try context.save()
    }

    // MARK: Members

    /// Adds people to the end. Expenses shared by "everyone" keep their current people,
    /// so a latecomer doesn't suddenly owe for earlier bills.
    func addMembers(_ people: [Person], to hangout: Hangout) throws {
        let existing = Set(hangout.memberIDs)
        let newcomers = people.filter { !existing.contains($0.id) }
        guard !newcomers.isEmpty else { return }
        for expense in hangout.expenses ?? [] where expense.participantIDs.isEmpty {
            expense.participantIDs = hangout.memberIDs
        }
        var index = (hangout.memberships ?? []).map(\.sortIndex).max() ?? -1
        for person in newcomers {
            index += 1
            context.insert(Membership(person: person, hangout: hangout, sortIndex: index))
        }
        try touch(hangout)
    }

    /// A member can leave while nothing refers to them by name: no expense they paid or were
    /// picked for, no rule, no payment.
    func canRemove(_ person: Person, from hangout: Hangout) -> Bool {
        let id = person.id
        guard hangout.memberIDs.count > 2 else { return false }
        for expense in hangout.expenses ?? [] {
            if expense.payerID == id || expense.coPayerIDs.contains(id) || expense.participantIDs.contains(id) { return false }
            if (expense.rules ?? []).contains(where: { $0.memberID == id || $0.covererID == id }) { return false }
            if (expense.items ?? []).contains(where: { $0.memberIDs.contains(id) }) { return false }
        }
        if (hangout.rules ?? []).contains(where: { $0.memberID == id || $0.covererID == id }) { return false }
        if (hangout.payments ?? []).contains(where: { $0.fromID == id || $0.toID == id }) { return false }
        return true
    }

    func removeMember(_ person: Person, from hangout: Hangout) throws {
        guard canRemove(person, from: hangout) else {
            if hangout.memberIDs.count <= 2 { throw ServiceError.notEnoughPeople }
            throw ServiceError.memberInUse(name: person.displayName)
        }
        for membership in hangout.memberships ?? [] where membership.person?.id == person.id {
            context.delete(membership)
        }
        try touch(hangout)
    }

    // MARK: Expenses

    /// What the hangout would look like with this draft saved.
    func preview(_ draft: ExpenseDraft, in hangout: Hangout) -> Result<HangoutResult, SplitError> {
        let input = SplitInputMapper.input(for: hangout, draft: expenseInput(draft, in: hangout))
        return Result { () throws(SplitError) in try SplitEngine.calculate(input, style: style(of: hangout)) }
    }

    @discardableResult
    func save(_ draft: ExpenseDraft, in hangout: Hangout) throws -> Expense {
        guard draft.total.isPositive, draft.bill?.total.isPositive != false else { throw ServiceError.invalidAmount }
        guard !draft.participantIDs.isEmpty else { throw ServiceError.noParticipants }
        if case .failure(let error) = preview(draft, in: hangout) {
            throw ServiceError.split(SplitErrorText.message(for: error, in: hangout))
        }

        let expense: Expense
        if let existing = (hangout.expenses ?? []).first(where: { $0.id == draft.id }) {
            expense = existing
        } else {
            let nextIndex = ((hangout.expenses ?? []).map(\.sortIndex).max() ?? -1) + 1
            expense = Expense(title: "", totalMinor: 0, payerID: draft.payerID, sortIndex: nextIndex)
            expense.id = draft.id
            expense.hangout = hangout
            context.insert(expense)
        }
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        expense.title = title.isEmpty ? String(localized: "Expense") : title
        expense.totalMinor = draft.total.minor
        expense.bill = draft.bill
        expense.payerID = draft.payerID
        expense.coPayers = draft.coPayers.mapValues(\.minor)
        expense.participantIDs = storedParticipants(draft.participantIDs, in: hangout)
        expense.subtotalMinor = draft.calculator?.subtotal.minor
        expense.taxBasisPoints = draft.calculator?.taxBasisPoints
        expense.tipBasisPoints = draft.calculator?.tipBasisPoints

        for record in expense.rules ?? [] { context.delete(record) }
        for rule in expenseRules(draft) {
            let record = RuleRecord(rule, scope: .expense)
            record.expense = expense
            context.insert(record)
        }
        if let decide = draft.itemsDecide { expense.itemsDecide = decide }
        if let items = draft.items, items != expense.itemDrafts {
            for item in expense.items ?? [] { context.delete(item) }
            for (index, item) in items.enumerated() {
                let saved = ExpenseItem(title: item.title, amountMinor: item.amount.minor, sortIndex: index, memberIDs: item.memberIDs)
                saved.expense = expense
                context.insert(saved)
            }
        }
        try touch(hangout)
        return expense
    }

    func delete(_ expense: Expense) throws {
        let hangout = expense.hangout
        context.delete(expense)
        if let hangout { try touch(hangout) } else { try context.save() }
    }

    /// What a currency last came to in this hangout, so the next bill starts from it.
    func lastRate(from currencyCode: String, in hangout: Hangout) -> ExchangeRate? {
        (hangout.expenses ?? []).filter { $0.billCurrencyCode == currencyCode }.max { $0.createdAt < $1.createdAt }.flatMap { expense in
            expense.bill.flatMap { ExchangeRate(bill: $0.total, billExponent: MoneyFormatter(currencyCode: currencyCode).exponent,
                                                cost: Money(minor: expense.totalMinor), costExponent: hangout.formatter.exponent) }
        }
    }

    /// Other currencies bills here were in, most used first.
    func otherCurrencies(in hangout: Hangout) -> [String] {
        let counts = (hangout.expenses ?? []).compactMap(\.billCurrencyCode).reduce(into: [String: Int]()) { $0[$1, default: 0] += 1 }
        return counts.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
    }

    // MARK: Rules

    /// Each person's exceptions for one expense (empty for a new one).
    func memberRules(in expense: Expense?) -> [UUID: MemberRules] {
        rulesByMember(expense?.rules ?? [])
    }

    /// Each person's exceptions for the whole night.
    func hangoutRules(in hangout: Hangout) -> [UUID: MemberRules] {
        rulesByMember(hangout.rules ?? [])
    }

    /// What the hangout would look like with one person's night-long rules changed.
    func previewHangoutRules(_ rules: MemberRules, for personID: UUID, in hangout: Hangout) -> Result<HangoutResult, SplitError> {
        var all = hangoutRules(in: hangout)
        all[personID] = rules
        let engineRules = hangout.memberIDs.flatMap { id in all[id]?.rules(for: id, scope: .hangout) ?? [] }
        let input = SplitInputMapper.input(for: hangout, hangoutRules: engineRules)
        return Result { () throws(SplitError) in try SplitEngine.calculate(input, style: style(of: hangout)) }
    }

    /// Replaces one person's night-long rules. Refuses rules the engine can't calculate.
    func saveHangoutRules(_ rules: MemberRules, for personID: UUID, in hangout: Hangout) throws {
        if case .failure(let error) = previewHangoutRules(rules, for: personID, in: hangout) {
            throw ServiceError.split(SplitErrorText.message(for: error, in: hangout))
        }
        for record in hangout.rules ?? [] where record.memberID == personID {
            context.delete(record)
        }
        for rule in rules.rules(for: personID, scope: .hangout) {
            let record = RuleRecord(rule, scope: .hangout)
            record.hangout = hangout
            context.insert(record)
        }
        try touch(hangout)
    }

    private func rulesByMember(_ records: [RuleRecord]) -> [UUID: MemberRules] {
        let members = Set(records.map(\.memberID))
        return Dictionary(uniqueKeysWithValues: members.map { ($0, MemberRules(records: records, member: $0)) })
    }

    // MARK: Calculating and settling

    func calculate(_ hangout: Hangout) -> Result<HangoutResult, SplitError> {
        let input = SplitInputMapper.input(for: hangout)
        return Result { () throws(SplitError) in try SplitEngine.calculate(input, style: style(of: hangout)) }
    }

    func status(for hangout: Hangout) -> HangoutStatus {
        let total = Money(minor: hangout.totalMinor)
        let hasExpenses = !(hangout.expenses ?? []).isEmpty
        guard case .success(let result) = calculate(hangout) else {
            return HangoutStatus(total: total, owing: 0, paid: 0, hasExpenses: hasExpenses, hasError: true)
        }
        let stillOwing = Set(result.transfers.map(\.from))
        let paidSomething = Set((hangout.payments ?? []).filter { $0.kind == .settlement }.map { MemberID($0.fromID) })
        let owing = stillOwing.union(paidSomething)
        return HangoutStatus(
            total: total,
            owing: owing.count,
            paid: owing.subtracting(stillOwing).count,
            hasExpenses: hasExpenses,
            hasError: false,
            mine: hangout.orderedPeople.first(where: \.isMe).flatMap { result.net[MemberID($0.id)] } ?? .zero
        )
    }

    /// This is still to be paid, exactly as it was shown.
    func isOpen(_ transfer: Transfer, kind: Payment.Kind = .settlement, in hangout: Hangout) -> Bool {
        guard case .success(let result) = calculate(hangout) else { return false }
        return (kind == .iou ? result.ious : result.transfers).contains(transfer)
    }

    /// Records that a transfer was paid in full. `kind: .iou` checks off a coverage IOU.
    @discardableResult
    func checkOff(_ transfer: Transfer, kind: Payment.Kind = .settlement, in hangout: Hangout) throws -> Payment {
        try record(PaymentDraft(from: transfer.from.rawValue, to: transfer.to.rawValue, amount: transfer.amount, kind: kind),
                   in: hangout)
    }

    /// Someone paid everything they still owe here, whoever it goes to. IOUs are between two friends and stay.
    /// - Returns: what was recorded, to undo it. Empty when they owe nothing.
    @discardableResult
    func settle(_ person: UUID, in hangout: Hangout) throws -> [Payment] {
        guard case .success(let result) = calculate(hangout) else { throw ServiceError.invalidPayment }
        return try result.transfers.filter { $0.from.rawValue == person }.map { try checkOff($0, in: hangout) }
    }

    /// Records a payment, full or partial. More than is owed is allowed: it shows as owed back.
    @discardableResult
    func record(_ draft: PaymentDraft, in hangout: Hangout) throws -> Payment {
        guard draft.amount.isPositive else { throw ServiceError.invalidAmount }
        let members = Set(hangout.memberIDs)
        guard draft.from != draft.to, members.contains(draft.from), members.contains(draft.to) else {
            throw ServiceError.invalidPayment
        }
        let payment = Payment(fromID: draft.from, toID: draft.to, amountMinor: draft.amount.minor, kind: draft.kind)
        payment.id = draft.id
        let method = draft.method.trimmingCharacters(in: .whitespacesAndNewlines)
        let note = draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
        payment.method = method.isEmpty ? nil : method
        payment.note = note.isEmpty ? nil : note
        payment.paidAt = draft.paidAt
        payment.hangout = hangout
        context.insert(payment)
        try touch(hangout)
        return payment
    }

    /// Payment methods used before, most recent first, then the usual ones.
    func paymentMethods(limit: Int = 5) -> [String] {
        var descriptor = FetchDescriptor<Payment>(sortBy: [SortDescriptor(\.paidAt, order: .reverse)])
        descriptor.fetchLimit = 200
        let used = ((try? context.fetch(descriptor)) ?? []).compactMap(\.method)
        let defaults = [String(localized: "Cash"), String(localized: "Bank transfer")]
        var seen: Set<String> = []
        return (used + defaults).filter { seen.insert($0.lowercased()).inserted }.prefix(limit).map { $0 }
    }

    /// Unchecks: removes the payment, so the amount is owed again.
    func undo(_ payment: Payment) throws {
        let hangout = payment.hangout
        context.delete(payment)
        if let hangout { try touch(hangout) } else { try context.save() }
    }

    /// By id: one of them may have been undone already, somewhere else.
    func undo(_ ids: [UUID], in hangout: Hangout) throws {
        for payment in (hangout.payments ?? []) where ids.contains(payment.id) { try undo(payment) }
    }

    // MARK: Helpers

    /// The part of someone's share that comes from the receipt's items, as extras.
    func itemRules(_ draft: ExpenseDraft, in hangout: Hangout) -> [Rule] {
        let saved = (hangout.expenses ?? []).first { $0.id == draft.id }
        guard draft.itemsDecide ?? saved?.itemsDecide ?? false else { return [] }
        return SplitInputMapper.itemRules(draft.items ?? saved?.itemDrafts ?? [], total: draft.total, besides: expenseRules(draft),
                                          participants: storedParticipants(draft.participantIDs, in: hangout))
    }

    private func expenseInput(_ draft: ExpenseDraft, in hangout: Hangout) -> ExpenseInput {
        ExpenseInput(
            id: ExpenseID(draft.id),
            total: draft.total,
            payer: MemberID(draft.payerID),
            coPayers: Dictionary(uniqueKeysWithValues: draft.coPayers.map { (MemberID($0), $1) }),
            participants: Set(storedParticipants(draft.participantIDs, in: hangout).map(MemberID.init)),
            rules: expenseRules(draft) + itemRules(draft, in: hangout)
        )
    }

    /// Rules for the people sharing the draft, in a stable order.
    private func expenseRules(_ draft: ExpenseDraft) -> [Rule] {
        draft.memberRules
            .filter { draft.participantIDs.contains($0.key) }
            .sorted { $0.key.uuidString < $1.key.uuidString }
            .flatMap { $0.value.rules(for: $0.key, scope: .expense) }
    }

    /// Everyone selected is stored as an empty list ("everyone").
    private func storedParticipants(_ ids: Set<UUID>, in hangout: Hangout) -> [UUID] {
        let members = hangout.memberIDs
        return Set(members) == ids ? [] : members.filter(ids.contains)
    }

    private func style(of hangout: Hangout) -> SettlementStyle {
        hangout.settlementStyle == "direct" ? .direct : .simplified
    }

    private func touch(_ hangout: Hangout) throws {
        hangout.updatedAt = .now
        try context.save()
    }
}
