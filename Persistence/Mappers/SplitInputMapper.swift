import Foundation
import SplitKit

/// Turns saved models into SplitKit input. The engine never sees SwiftData.
@MainActor
enum SplitInputMapper {
    /// - Parameters:
    ///   - draft: an expense being edited (same id replaces the saved one) or added (new id).
    ///   - hangoutRules: replaces the saved hangout-scope rules, for previewing a change.
    static func input(for hangout: Hangout, draft: ExpenseInput? = nil, hangoutRules: [Rule]? = nil) -> HangoutInput {
        var expenses = hangout.orderedExpenses.map(expenseInput)
        if let draft {
            if let index = expenses.firstIndex(where: { $0.id == draft.id }) {
                expenses[index] = draft
            } else {
                expenses.append(draft)
            }
        }
        return HangoutInput(
            members: hangout.memberIDs.map(MemberID.init),
            roundingUnit: hangout.roundingUnitMinor,
            rules: hangoutRules ?? orderedRules(hangout.rules ?? [], in: hangout).compactMap(rule),
            expenses: expenses,
            payments: (hangout.payments ?? []).sorted { $0.paidAt < $1.paidAt }.map(paymentInput)
        )
    }

    static func expenseInput(_ expense: Expense) -> ExpenseInput {
        let rules = orderedRules(expense.rules ?? [], in: expense.hangout).compactMap(rule)
        return ExpenseInput(
            id: ExpenseID(expense.id),
            total: Money(minor: expense.totalMinor),
            payer: MemberID(expense.payerID),
            coPayers: Dictionary(uniqueKeysWithValues: expense.coPayers.map { (MemberID($0), Money(minor: $1)) }),
            participants: Set(expense.participantIDs.map(MemberID.init)),
            rules: rules + (expense.itemsDecide ? itemRules(expense.itemDrafts, total: Money(minor: expense.totalMinor), besides: rules,
                                                            participants: expense.participantIDs) : [])
        )
    }

    /// What each person had, as extras. Never stored: it's an answer, and answers go stale.
    static func itemRules(_ items: [ItemDraft], total: Money, besides rules: [Rule], participants: [UUID]) -> [Rule] {
        ReceiptSplit.rules(
            items: items.map { ReceiptItem(title: $0.title, amount: $0.amount, members: $0.memberIDs.map(MemberID.init)) },
            total: total, besides: rules, participants: Set(participants.map(MemberID.init))
        )
    }

    /// Relationship arrays have no order; sort by member order so results are stable.
    private static func orderedRules(_ records: [RuleRecord], in hangout: Hangout?) -> [RuleRecord] {
        let order = Dictionary(uniqueKeysWithValues: (hangout?.memberIDs ?? []).enumerated().map { ($1, $0) })
        return records.sorted {
            let a = order[$0.memberID] ?? .max, b = order[$1.memberID] ?? .max
            return a != b ? a < b : ($0.kindRaw, $0.id.uuidString) < ($1.kindRaw, $1.id.uuidString)
        }
    }

    static func paymentInput(_ payment: Payment) -> PaymentInput {
        PaymentInput(
            from: MemberID(payment.fromID),
            to: MemberID(payment.toID),
            amount: Money(minor: payment.amountMinor),
            kind: payment.kind == .iou ? .iou : .settlement
        )
    }

    /// Nil when a stored rule is missing a field it needs (it's skipped, not guessed).
    static func rule(_ record: RuleRecord) -> Rule? {
        let member = MemberID(record.memberID)
        let amount = record.amountMinor.map { Money(minor: $0) }
        switch record.kind {
        case .excluded:
            return .excluded(member)
        case .fixed:
            return amount.map { .fixed(member, $0) }
        case .fixedForHangout:
            return amount.map { .fixedForHangout(member, $0) }
        case .extra:
            return amount.map { .extra(member, title: record.title ?? "", $0) }
        case .weight:
            return record.weightHundredths.map { .weight(member, hundredths: $0) }
        case .coveredBy:
            return record.covererID.map { .coveredBy(member, coverer: MemberID($0), trackIOU: record.trackIOU) }
        }
    }
}
