import Foundation

/// What one unit of a bill's currency is worth in the hangout's. See docs/SPLIT_RULES.md §12.
public struct ExchangeRate: Hashable, Sendable {
    /// In whole units: 1.12 when 1 CHF is 1.12 USD. Always above zero.
    public let value: Decimal

    public init?(_ value: Decimal) {
        guard value.isFinite, value > 0 else { return nil }
        self.value = value
    }

    /// The rate a bill was really paid at. Each amount comes with its currency's decimal digits.
    public init?(bill: Money, billExponent: Int, cost: Money, costExponent: Int) {
        guard bill.isPositive, cost.isPositive else { return nil }
        self.init(cost.decimal(exponent: costExponent) / bill.decimal(exponent: billExponent))
    }

    /// What a bill comes to in the hangout's currency. Nil when that's nothing, or too much to count.
    public func cost(of bill: Money, billExponent: Int, costExponent: Int) -> Money? {
        Money(decimal: bill.decimal(exponent: billExponent) * value, exponent: costExponent).flatMap { $0.isPositive ? $0 : nil }
    }
}
