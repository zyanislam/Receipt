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

    init(hangout: Hangout, expense: Expense?, service: HangoutService) {
        self.hangout = hangout
        self.expense = expense
        self.service = service
        self.formatter = hangout.formatter
        self.draftID = expense?.id ?? UUID()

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
    }

    var isNew: Bool { expense == nil }
    var members: [Person] { hangout.orderedPeople }

    var amount: Money? {
        guard let money = formatter.money(from: amountText), money.isPositive else { return nil }
        return money
    }

    var draft: ExpenseDraft? {
        guard let amount, !participantIDs.isEmpty else { return nil }
        return ExpenseDraft(id: draftID, title: title, total: amount, payerID: payerID, participantIDs: participantIDs)
    }

    var preview: Result<HangoutResult, SplitError>? {
        draft.map { service.preview($0, in: hangout) }
    }

    /// Each sharing member's part of this expense, in member order.
    var shares: [(person: Person, amount: Money)] {
        guard case .success(let result) = preview else { return [] }
        let expenseShares = result.expenseShares[ExpenseID(draftID)] ?? [:]
        return members.compactMap { person in
            guard participantIDs.contains(person.id) else { return nil }
            return (person, expenseShares[MemberID(person.id)] ?? .zero)
        }
    }

    /// Why it can't be saved yet, if it can't.
    var problem: String? {
        if !amountText.isEmpty && amount == nil { return String(localized: "Enter an amount above zero.") }
        if participantIDs.isEmpty { return String(localized: "Pick at least one person to share this.") }
        if case .failure(let error) = preview { return SplitErrorText.message(for: error, in: hangout) }
        return nil
    }

    var canSave: Bool { draft != nil && problem == nil }

    var allSelected: Bool { participantIDs.count == members.count }

    func toggle(_ person: Person) {
        if participantIDs.contains(person.id) { participantIDs.remove(person.id) } else { participantIDs.insert(person.id) }
    }

    func selectAll() {
        participantIDs = allSelected ? [] : Set(members.map(\.id))
    }

    func save() throws {
        guard let draft else { throw ServiceError.invalidAmount }
        try service.save(draft, in: hangout)
    }

    func delete() throws {
        guard let expense else { return }
        try service.delete(expense)
    }
}
