import Foundation

/// Words for balances between you and someone.
enum BalanceText {
    /// "Owes you $20.00", "You owe $5.00", both when currencies differ in direction, or nil when square.
    static func withMe(_ amounts: Amounts, locale: Locale = .current) -> String? {
        var parts: [String] = []
        let theyOwe = amounts.positive
        let iOwe = amounts.negated.positive
        if !theyOwe.isZero { parts.append(String(localized: "Owes you \(theyOwe.formatted(locale: locale))")) }
        if !iOwe.isZero { parts.append(String(localized: "You owe \(iOwe.formatted(locale: locale))")) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
