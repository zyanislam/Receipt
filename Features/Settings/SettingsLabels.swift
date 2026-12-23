import Foundation

extension RoundingChoice {
    var label: String {
        switch self {
        case .exact: String(localized: "Exact")
        case .one: String(localized: "Whole numbers")
        case .five: String(localized: "Nearest 5")
        case .ten: String(localized: "Nearest 10")
        }
    }
}

extension Appearance {
    var label: String {
        switch self {
        case .system: String(localized: "System")
        case .light: String(localized: "Light")
        case .dark: String(localized: "Dark")
        }
    }
}

extension SettleUpStyle {
    var label: String {
        switch self {
        case .simplified: String(localized: "Fewest payments")
        case .direct: String(localized: "Pay back whoever paid")
        }
    }

    /// One word, for the switch on Settle up.
    var shortLabel: String {
        switch self {
        case .simplified: String(localized: "Fewest")
        case .direct: String(localized: "Direct")
        }
    }

    var explanation: String {
        switch self {
        case .simplified: String(localized: "Balances are netted so as few payments as possible are needed.")
        case .direct: String(localized: "Everyone pays back the people who paid for what they shared.")
        }
    }
}

enum CurrencyName {
    /// "Bangladeshi Taka (BDT)".
    static func label(_ code: String, locale: Locale = .current) -> String {
        let name = locale.localizedString(forCurrencyCode: code) ?? code
        return "\(name) (\(code))"
    }
}

extension AppLock.Delay {
    var label: String {
        switch self {
        case .none: String(localized: "Straight away")
        case .minute: String(localized: "After 1 minute")
        case .fiveMinutes: String(localized: "After 5 minutes")
        }
    }
}
