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

    private func linked(_ items: [ReceiptItem], total: Money, rules: [Rule] = [], members: [MemberID] = Cast.four,
                        participants: Set<MemberID> = []) throws -> [MemberID: Money] {
        let all = rules + ReceiptSplit.rules(items: items, total: total, besides: rules, participants: participants)
        let expense = ExpenseInput(id: ExpenseID(.init()), total: total, payer: Cast.me, participants: participants, rules: all)
        let result = try SplitEngine.calculate(HangoutInput(members: members, expenses: [expense]))
        return result.expenseShares[expense.id] ?? [:]
    }

    /// E16: fixing a price moves what everyone owes, and the bill still adds up.
    @Test func fixingAPriceMovesTheShares() throws {
        let three = [Cast.me, Cast.ana, Cast.rafi]
        func shares(steak: Int64, total: Int64 = 9_900) throws -> [Money] {
            let items = [ReceiptItem(title: "Steak", amount: Money(minor: steak), members: [Cast.ana]),
                         ReceiptItem(title: "Salad", amount: Money(minor: 3_000))]
            let result = try linked(items, total: Money(minor: total), members: three)
            return three.map { result[$0]! }
        }
        #expect(try shares(steak: 6_000) == [1_100, 7_700, 1_100].map { Money(minor: $0) })
        #expect(try shares(steak: 5_000) == [1_238, 7_425, 1_237].map { Money(minor: $0) })
        #expect(try shares(steak: 6_000, total: 10_800) == [1_200, 8_400, 1_200].map { Money(minor: $0) }, "a later tip follows too")
    }

    @Test func whatWasSetByHandWins() throws {
        let items = [ReceiptItem(title: "Steak", amount: amt(600), members: [Cast.ana]),
                     ReceiptItem(title: "Pizza", amount: amt(300), members: [Cast.me, Cast.rafi])]
        // Rafi pays exactly 100 and Ana's coffee was 50: 750 of 900 is left for the items.
        let shares = try linked(items, total: amt(900), rules: [.fixed(Cast.rafi, amt(100)), .extra(Cast.ana, title: "Coffee", amt(50))])
        #expect(shares == [Cast.me: amt(250), Cast.ana: amt(550), Cast.rafi: amt(100), Cast.sam: .zero])
        // His own steak, but a fixed amount: it's shared by the others.
        let fixed = try linked([ReceiptItem(title: "Steak", amount: amt(600), members: [Cast.ana])], total: amt(600), rules: [.fixed(Cast.ana, amt(0))])
        #expect(fixed == [Cast.me: amt(200), Cast.ana: .zero, Cast.rafi: amt(200), Cast.sam: amt(200)])
    }

    @Test func someoneNotSharingTheExpenseIsNotCharged() throws {
        let items = [ReceiptItem(title: "Steak", amount: amt(600), members: [Cast.sam]), ReceiptItem(title: "Tea", amount: amt(300), members: [Cast.ana])]
        #expect(try linked(items, total: amt(900), participants: [Cast.me, Cast.ana])
                == [Cast.me: amt(300), Cast.ana: amt(600), Cast.rafi: .zero, Cast.sam: .zero])
    }

    @Test(arguments: 0..<300) func linkedItemsAlwaysAddUp(seed: Int) throws {
        var rng = SplitMix64(seed: UInt64(seed))
        let members = Array(Cast.five.prefix(Int.random(in: 2...5, using: &rng)))
        let items = (0..<Int.random(in: 0...8, using: &rng)).map { index in
            ReceiptItem(title: "\(index)", amount: Money(minor: .random(in: 0...90_000, using: &rng)), members: members.filter { _ in Bool.random(using: &rng) })
        }
        let total = Money(minor: .random(in: 1...300_000, using: &rng))
        var rules: [Rule] = [], left = total.minor
        // Never the first member, so someone is always there for the rest.
        for member in members.dropFirst() where Bool.random(using: &rng) {
            let amount = Money(minor: .random(in: 0...left, using: &rng))
            left -= amount.minor
            rules.append(Bool.random(using: &rng) ? .fixed(member, amount) : .extra(member, title: "By hand", amount))
        }
        let shares = try linked(items, total: total, rules: rules, members: members)
        #expect(shares.values.sum() == total)
        for case .fixed(let member, let amount) in rules { #expect(shares[member] == amount) }
        #expect(shares.values.allSatisfy { !$0.isNegative })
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
