import Foundation
import SplitKit

/// Money in possibly several currencies (hangouts can use different ones). Never adds across currencies.
struct Amounts: Equatable, Sendable {
    private(set) var byCurrency: [String: Money] = [:]

    init() {}

    init(_ money: Money, currency: String) {
        add(money, currency: currency)
    }

    mutating func add(_ money: Money, currency: String) {
        let total = (byCurrency[currency] ?? .zero) + money
        byCurrency[currency] = total.isZero ? nil : total
    }

    mutating func add(_ other: Amounts) {
        for (currency, money) in other.byCurrency { add(money, currency: currency) }
    }

    var isZero: Bool { byCurrency.isEmpty }

    var negated: Amounts {
        var result = Amounts()
        for (currency, money) in byCurrency { result.add(-money, currency: currency) }
        return result
    }

    /// Only the positive amounts.
    var positive: Amounts {
        var result = Amounts()
        for (currency, money) in byCurrency where money.isPositive { result.add(money, currency: currency) }
        return result
    }

    /// "$20.00 · ৳450.00", currencies in alphabetical order. Empty when zero.
    func formatted(locale: Locale = .current) -> String { lines(locale: locale).joined(separator: " · ") }

    /// One text per currency, in the same order.
    func lines(locale: Locale = .current) -> [String] {
        byCurrency.keys.sorted().map { MoneyFormatter(currencyCode: $0, locale: locale).string(byCurrency[$0]!) }
    }
}
