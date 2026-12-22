import Foundation
import Observation
import SplitKit

/// The expense being added or edited, with a live preview of everyone's share.
@MainActor
@Observable
final class ExpenseEditorModel {
    let hangout: Hangout
    let expense: Expense?
    let formatter: MoneyFormatter
    private let service: HangoutService
    private let draftID: UUID

    var title: String
    var amountText: String
    var payerID: UUID
    var participantIDs: Set<UUID>
    /// Exceptions per person. Missing = equal split.
    private(set) var memberRules: [UUID: MemberRules]

    /// Work the total out from subtotal + tax + tip.
    var usesCalculator: Bool
    var subtotalText: String
    var taxText: String
    var tipText: String

    init(hangout: Hangout, expense: Expense?, service: HangoutService) {
        self.hangout = hangout
        self.expense = expense
        self.service = service
        self.formatter = hangout.formatter
        self.draftID = expense?.id ?? UUID()
        self.memberRules = service.memberRules(in: expense)

        let members = hangout.orderedPeople
        if let expense {
            title = expense.title
            amountText = hangout.formatter.editingString(Money(minor: expense.totalMinor))
            payerID = expense.payerID
            participantIDs = expense.participantIDs.isEmpty ? Set(members.map(\.id)) : Set(expense.participantIDs)
        } else {
            title = ""
            amountText = ""
            payerID = (members.first(where: \.isMe) ?? members.first)?.id ?? UUID()
            participantIDs = Set(members.map(\.id))
        }

        if let subtotal = expense?.subtotalMinor {
            usesCalculator = true
            subtotalText = hangout.formatter.editingString(Money(minor: subtotal))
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
              let subtotal = formatter.money(from: subtotalText), subtotal.isPositive,
              let tax = BillCalculator.basisPoints(from: taxText),
              let tip = BillCalculator.basisPoints(from: tipText)
        else { return nil }
        return BillCalculator.Inputs(subtotal: subtotal, taxBasisPoints: tax, tipBasisPoints: tip)
    }

    var amount: Money? {
        if usesCalculator { return calculatorInputs?.total }
        guard let money = formatter.money(from: amountText), money.isPositive else { return nil }
        return money
    }

    /// Switching the calculator on starts it from the typed amount, and off keeps its total.
    func setUsesCalculator(_ on: Bool) {
        if on, subtotalText.isEmpty { subtotalText = amountText }
        if !on, let total = calculatorInputs?.total { amountText = formatter.editingString(total) }
        usesCalculator = on
    }

    // MARK: Rules

    func rules(for person: UUID) -> MemberRules { memberRules[person] ?? MemberRules() }

    func setRules(_ rules: MemberRules, for person: UUID) {
        memberRules[person] = rules.isDefault ? nil : rules
    }

    func ruleSummary(for person: UUID) -> String? {
        RuleText(hangout: hangout).summary(rules(for: person), scope: .expense)
    }

    // MARK: Preview

    var draft: ExpenseDraft? {
        guard let amount, !participantIDs.isEmpty else { return nil }
        return ExpenseDraft(
            id: draftID,
            title: title,
            total: amount,
            payerID: payerID,
            participantIDs: participantIDs,
            memberRules: memberRules,
            calculator: usesCalculator ? calculatorInputs : nil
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
            if !subtotalText.isEmpty && (formatter.money(from: subtotalText)?.isPositive != true) {
                return String(localized: "Enter a subtotal above zero.")
            }
            if BillCalculator.basisPoints(from: taxText) == nil || BillCalculator.basisPoints(from: tipText) == nil {
                return String(localized: "Tax and tip are percentages, like 7.5.")
            }
        } else if !amountText.isEmpty && amount == nil {
            return String(localized: "Enter an amount above zero.")
        }
        if participantIDs.isEmpty { return String(localized: "Pick at least one person to share this.") }
        if case .failure(let error) = preview { return SplitErrorText.message(for: error, in: hangout) }
        return nil
    }

    var canSave: Bool { draft != nil && problem == nil }

    /// The save button's words: what will be saved, or what's still missing.
    var saveLabel: String {
        if canSave, let amount { return String(localized: "Save \(formatter.string(amount))") }
        if amount == nil { return String(localized: "Enter an amount") }
        if participantIDs.isEmpty { return String(localized: "Pick who shares this") }
        return String(localized: "Check the split")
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
