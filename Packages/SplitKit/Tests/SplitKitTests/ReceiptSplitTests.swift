import Foundation
import Testing
@testable import SplitKit

/// docs/SPLIT_RULES.md §11.
@Suite("Receipt split")
struct ReceiptSplitTests {
    private func shares(_ items: [ReceiptItem], total: Money, members: [MemberID] = Cast.four) throws -> [MemberID: Money] {
        let extras = ReceiptSplit.extras(items: items, total: total)
        let expense = ExpenseInput(id: ExpenseID(.init()), total: total, payer: Cast.me, participants: Set(members),
                                   rules: extras.map { .extra($0.member, title: $0.title, $0.amount) })
        let result = try SplitEngine.calculate(HangoutInput(members: members, expenses: [expense]))
        return result.expenseShares[expense.id] ?? [:]
    }

    /// E14: the worked example.
    @Test func taxAndTipFollowWhatYouHad() throws {
        let shares = try shares([
            ReceiptItem(title: "Steak", amount: amt(600), members: [Cast.ana]),
            ReceiptItem(title: "Pizza", amount: amt(300), members: [Cast.me, Cast.rafi]),
            ReceiptItem(title: "Water", amount: amt(100)),
        ], total: amt(1200))
        #expect(shares[Cast.ana] == amt(750), "720 for the steak with its tax, 30 of the water")
        #expect(shares[Cast.me] == amt(210))
        #expect(shares[Cast.rafi] == amt(210))
        #expect(shares[Cast.sam] == amt(30))
    }

    @Test func aDiscountIsSharedTheSameWay() throws {
        let shares = try shares([
            ReceiptItem(title: "Steak", amount: amt(300), members: [Cast.ana]),
            ReceiptItem(title: "Soup", amount: amt(100), members: [Cast.me]),
        ], total: amt(200))
        #expect(shares == [Cast.me: amt(50), Cast.ana: amt(150), Cast.rafi: .zero, Cast.sam: .zero])
    }

    @Test func nobodyPaysCentsForWhatTheyDidNotHave() throws {
        let shares = try shares([
            ReceiptItem(title: "A", amount: Money(minor: 333), members: [Cast.ana]),
            ReceiptItem(title: "B", amount: Money(minor: 333), members: [Cast.rafi, Cast.sam, Cast.ana]),
        ], total: Money(minor: 1000))
        #expect(shares[Cast.me] == .zero)
        #expect(shares.values.sum() == Money(minor: 1000))
    }

    @Test func emptyAndFreeLinesAreIgnored() {
        #expect(ReceiptSplit.extras(items: [], total: amt(10)).isEmpty)
        #expect(ReceiptSplit.extras(items: [ReceiptItem(title: "Bread", amount: .zero, members: [Cast.me])], total: amt(10)).isEmpty)
        #expect(ReceiptSplit.extras(items: [ReceiptItem(title: "Tea", amount: amt(5), members: [Cast.me])], total: .zero).isEmpty)
    }

    @Test(arguments: 0..<300) func alwaysAddsUp(seed: Int) throws {
        var rng = SplitMix64(seed: UInt64(seed))
        let members = Array(Cast.five.prefix(Int.random(in: 2...5, using: &rng)))
        let items = (0..<Int.random(in: 1...12, using: &rng)).map { index in
            ReceiptItem(title: "\(index)", amount: Money(minor: .random(in: 0...90_000, using: &rng)),
                        members: members.filter { _ in Bool.random(using: &rng) && Bool.random(using: &rng) })
        }
        let printed = items.map(\.amount).sum().minor
        let total = Money(minor: max(1, printed * Int64.random(in: 60...140, using: &rng) / 100))
        let extras = ReceiptSplit.extras(items: items, total: total)
        #expect(extras.map(\.amount).sum() <= total)
        #expect(extras.allSatisfy { $0.amount.isPositive })
        if printed > 0 && items.allSatisfy({ $0.amount.isZero || !$0.members.isEmpty }) {
            #expect(extras.map(\.amount).sum() == total)
        }
        #expect(try shares(items, total: total, members: members).values.sum() == total)
    }
}
