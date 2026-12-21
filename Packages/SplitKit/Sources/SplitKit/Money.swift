/// An amount of money in minor units (cents, paisa). Never a floating-point value.
///
/// The currency lives on the hangout, not on each amount, so `Money` is just a
/// checked integer. See docs/SPLIT_RULES.md §1.
public struct Money: Hashable, Comparable, Sendable, Codable {
    public var minor: Int64

    public init(minor: Int64) {
        self.minor = minor
    }

    public static let zero = Money(minor: 0)

    public var isZero: Bool { minor == 0 }
    public var isNegative: Bool { minor < 0 }
    public var isPositive: Bool { minor > 0 }

    public static func < (lhs: Money, rhs: Money) -> Bool { lhs.minor < rhs.minor }

    public static func + (lhs: Money, rhs: Money) -> Money { Money(minor: lhs.minor + rhs.minor) }
    public static func - (lhs: Money, rhs: Money) -> Money { Money(minor: lhs.minor - rhs.minor) }
    public static prefix func - (value: Money) -> Money { Money(minor: -value.minor) }
    public static func * (lhs: Money, rhs: Int64) -> Money { Money(minor: lhs.minor * rhs) }

    public static func += (lhs: inout Money, rhs: Money) { lhs = lhs + rhs }
    public static func -= (lhs: inout Money, rhs: Money) { lhs = lhs - rhs }
}

extension Money: CustomStringConvertible {
    /// Debug form only. Use the app's MoneyFormatter for anything a person sees.
    public var description: String { "\(minor)m" }
}

extension Sequence where Element == Money {
    public func sum() -> Money { reduce(.zero, +) }
}
