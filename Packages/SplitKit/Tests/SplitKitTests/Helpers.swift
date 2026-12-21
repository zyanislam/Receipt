import Foundation
@testable import SplitKit

/// The cast from docs/SPLIT_RULES.md §9, in member order.
enum Cast {
    static let me = MemberID(UUID(uuidString: "00000000-0000-0000-0000-000000000001")!)
    static let ana = MemberID(UUID(uuidString: "00000000-0000-0000-0000-000000000002")!)
    static let rafi = MemberID(UUID(uuidString: "00000000-0000-0000-0000-000000000003")!)
    static let sam = MemberID(UUID(uuidString: "00000000-0000-0000-0000-000000000004")!)
    static let tia = MemberID(UUID(uuidString: "00000000-0000-0000-0000-000000000005")!)

    static let four = [me, ana, rafi, sam]
    static let five = [me, ana, rafi, sam, tia]
}

/// Whole major units for a 2-decimal currency: `amt(300)` = 300.00 = 30000 minor.
func amt(_ major: Int64) -> Money { Money(minor: major * 100) }

extension HangoutResult {
    func share(_ member: MemberID, of expense: ExpenseID) -> Money { expenseShares[expense]?[member] ?? .zero }
    func owes(_ member: MemberID) -> Money { responsibility[member] ?? .zero }
}

/// Checks the invariants every result must keep. Returns a description of the first broken one.
func brokenInvariant(_ input: HangoutInput, _ result: HangoutResult, style: SettlementStyle) -> String? {
    for expense in input.expenses {
        let sum = (result.expenseShares[expense.id] ?? [:]).values.sum()
        if sum != expense.total { return "shares of \(expense.id) add to \(sum), not \(expense.total)" }
    }
    let total = input.expenses.map(\.total).sum()
    if result.totals.values.sum() != total { return "totals add to \(result.totals.values.sum()), not \(total)" }
    if result.responsibility.values.sum() != total { return "responsibility adds to \(result.responsibility.values.sum()), not \(total)" }
    if result.net.values.sum() != .zero { return "net adds to \(result.net.values.sum())" }
    for member in input.members {
        let lines = (result.explanations[member] ?? []).map(\.amount).sum()
        if lines != result.owes(member) { return "lines for \(member) add to \(lines), not \(result.owes(member))" }
    }
    var balance = result.net
    for transfer in result.transfers {
        if !transfer.amount.isPositive { return "non-positive transfer \(transfer)" }
        balance[transfer.from]! += transfer.amount
        balance[transfer.to]! -= transfer.amount
    }
    if balance.values.contains(where: { !$0.isZero }) { return "transfers don't settle: \(balance)" }
    if style == .simplified && result.transfers.count > max(0, input.members.count - 1) {
        return "\(result.transfers.count) transfers for \(input.members.count) members"
    }
    if result.ious.contains(where: { !$0.amount.isPositive }) { return "non-positive IOU" }
    return nil
}
