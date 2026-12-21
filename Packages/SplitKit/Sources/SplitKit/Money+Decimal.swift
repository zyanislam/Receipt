import Foundation

extension Money {
    /// Converts a typed amount to minor units, e.g. `12.5` with exponent 2 → 1250.
    /// Extra decimal places are rounded half away from zero. Nil if it doesn't fit in Int64.
    public init?(decimal: Decimal, exponent: Int) {
        guard exponent >= 0, decimal.isFinite else { return nil }
        var scaled = decimal * Decimal(sign: .plus, exponent: exponent, significand: 1)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        guard rounded >= Decimal(Int64.min), rounded <= Decimal(Int64.max) else { return nil }
        self.init(minor: NSDecimalNumber(decimal: rounded).int64Value)
    }

    /// The amount in major units, e.g. 1250 with exponent 2 → 12.5.
    public func decimal(exponent: Int) -> Decimal {
        Decimal(minor) * Decimal(sign: .plus, exponent: -exponent, significand: 1)
    }
}
