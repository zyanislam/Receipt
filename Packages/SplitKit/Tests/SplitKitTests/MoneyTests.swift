import Testing
@testable import SplitKit

@Suite("Money")
struct MoneyTests {
    @Test func arithmetic() {
        let a = Money(minor: 1200)
        let b = Money(minor: 450)
        #expect(a + b == Money(minor: 1650))
        #expect(a - b == Money(minor: 750))
        #expect(-b == Money(minor: -450))
        #expect(b * 3 == Money(minor: 1350))
    }

    @Test func compoundAssignment() {
        var total = Money.zero
        total += Money(minor: 300)
        total -= Money(minor: 100)
        #expect(total == Money(minor: 200))
    }

    @Test func comparisonAndSign() {
        #expect(Money(minor: 1) > .zero)
        #expect(Money(minor: -1).isNegative)
        #expect(Money.zero.isZero)
        #expect(!Money(minor: 5).isNegative)
    }

    @Test func sumOfSequence() {
        let shares = [300, 300, 300, 300].map { Money(minor: $0) }
        #expect(shares.sum() == Money(minor: 1200))
        #expect([Money]().sum() == .zero)
    }
}

@Suite("Rule")
struct RuleTests {
    @Test func memberIsTheSubjectOfEveryRule() {
        let ana = MemberID()
        let rafi = MemberID()
        let rules: [Rule] = [
            .excluded(ana),
            .fixed(ana, Money(minor: 150)),
            .fixedForHangout(ana, Money(minor: 1000)),
            .extra(ana, title: "Cocktail", Money(minor: 200)),
            .weight(ana, hundredths: 200),
            .coveredBy(ana, coverer: rafi, trackIOU: true),
        ]
        #expect(rules.allSatisfy { $0.member == ana })
    }
}
