import Foundation
import Testing
@testable import SplitKit

/// docs/SPLIT_RULES.md §12.
@Suite("Bills in another currency")
struct ExchangeRateTests {
    @Test("E17: francs on a dollar trip")
    func e17() throws {
        let me = MemberID(UUID()), ana = MemberID(UUID())
        let bill = Money(minor: 5_450)
        let rate = try #require(ExchangeRate(Decimal(string: "1.12")!))
        let cost = try #require(rate.cost(of: bill, billExponent: 2, costExponent: 2))
        #expect(cost == Money(minor: 6_104))
        let items = [ReceiptItem(title: "Latte", amount: Money(minor: 900), members: [me, ana]),
                     ReceiptItem(title: "Gloki", amount: Money(minor: 500), members: [me]),
                     ReceiptItem(title: "Schnitzel", amount: Money(minor: 2_200), members: [ana]),
                     ReceiptItem(title: "Spätzli", amount: Money(minor: 1_850), members: [me, ana])]
        let extras = ReceiptSplit.extras(items: items, total: cost)
        #expect(extras.filter { $0.member == me }.map(\.amount).sum() == Money(minor: 2_100))
        #expect(extras.filter { $0.member == ana }.map(\.amount).sum() == Money(minor: 4_004))
    }

    @Test("E18: a currency without cents")
    func e18() throws {
        #expect(ExchangeRate(Decimal(string: "0.0067")!)?.cost(of: Money(minor: 3_000), billExponent: 0, costExponent: 2) == Money(minor: 2_010))
        #expect(ExchangeRate(Decimal(string: "149.25")!)?.cost(of: Money(minor: 2_010), billExponent: 2, costExponent: 0) == Money(minor: 3_000))
    }

    @Test func aRateMustBeAboveZero() {
        #expect(ExchangeRate(0) == nil && ExchangeRate(-1) == nil && ExchangeRate(.nan) == nil)
        #expect(ExchangeRate(bill: .zero, billExponent: 2, cost: Money(minor: 1), costExponent: 2) == nil)
        #expect(ExchangeRate(bill: Money(minor: 1), billExponent: 2, cost: .zero, costExponent: 2) == nil)
        // Rounds to nothing, or doesn't fit.
        #expect(ExchangeRate(Decimal(string: "0.001")!)?.cost(of: Money(minor: 1), billExponent: 2, costExponent: 2) == nil)
        #expect(ExchangeRate(Decimal(string: "1e30")!)?.cost(of: Money(minor: 1_000), billExponent: 2, costExponent: 2) == nil)
    }

    /// Opening a saved bill works its rate out again. That may never move the total, whatever the amounts.
    @Test func theRateGivesTheSameCostBack() throws {
        var random = SystemRandomNumberGenerator()
        for _ in 0..<2_000 {
            let bill = Money(minor: .random(in: 1...100_000_000, using: &random)), cost = Money(minor: .random(in: 1...100_000_000, using: &random))
            let (from, to) = (Int.random(in: 0...3, using: &random), Int.random(in: 0...3, using: &random))
            let rate = try #require(ExchangeRate(bill: bill, billExponent: from, cost: cost, costExponent: to))
            #expect(rate.cost(of: bill, billExponent: from, costExponent: to) == cost)
        }
    }
}
