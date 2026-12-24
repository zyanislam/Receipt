import Foundation
import Observation

/// How settle-up transfers are worked out. Stored on each hangout as its raw value.
enum SettleUpStyle: String, CaseIterable, Sendable {
    /// Fewest payments.
    case simplified
    /// Everyone pays back whoever paid each expense.
    case direct
}

/// Rounding choices, independent of currency. See docs/SPLIT_RULES.md §1.
enum RoundingChoice: String, CaseIterable, Sendable {
    /// To the smallest unit (cents).
    case exact
    case one, five, ten

    /// The rounding unit in minor units for a currency with this many decimals.
    func unitMinor(exponent: Int) -> Int64 {
        let major = Int64((0..<max(exponent, 0)).reduce(1) { acc, _ in acc * 10 })
        return switch self {
        case .exact: 1
        case .one: major
        case .five: 5 * major
        case .ten: 10 * major
        }
    }

    /// The choice matching a stored unit, if any.
    init?(unitMinor: Int64, exponent: Int) {
        guard let match = Self.allCases.first(where: { $0.unitMinor(exponent: exponent) == unitMinor }) else { return nil }
        self = match
    }
}

/// Light or dark, or whatever the iPhone is set to.
enum Appearance: String, CaseIterable, Sendable {
    case system, light, dark
}

/// Your defaults for new hangouts and shared summaries. Saved in UserDefaults.
@MainActor
@Observable
final class AppSettings {
    @ObservationIgnored private let defaults: UserDefaults

    var currencyCode: String {
        didSet { defaults.set(currencyCode, forKey: Keys.currency) }
    }
    var rounding: RoundingChoice {
        didSet { defaults.set(rounding.rawValue, forKey: Keys.rounding) }
    }
    var settleUpStyle: SettleUpStyle {
        didSet { defaults.set(settleUpStyle.rawValue, forKey: Keys.style) }
    }
    /// Added to the end of shared summaries, e.g. how to pay you.
    var paymentInstructions: String {
        didSet { defaults.set(paymentInstructions, forKey: Keys.instructions) }
    }

    var appearance: Appearance {
        didSet { defaults.set(appearance.rawValue, forKey: Keys.appearance) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        currencyCode = defaults.string(forKey: Keys.currency) ?? Locale.current.currency?.identifier ?? "USD"
        rounding = defaults.string(forKey: Keys.rounding).flatMap(RoundingChoice.init(rawValue:)) ?? .exact
        settleUpStyle = defaults.string(forKey: Keys.style).flatMap(SettleUpStyle.init(rawValue:)) ?? .simplified
        paymentInstructions = defaults.string(forKey: Keys.instructions) ?? ""
        appearance = defaults.string(forKey: Keys.appearance).flatMap(Appearance.init(rawValue:)) ?? .system
    }

    /// Settings that aren't saved anywhere, for tests and previews.
    static func ephemeral() -> AppSettings {
        AppSettings(defaults: UserDefaults(suiteName: "receipt.ephemeral.\(UUID().uuidString)")!)
    }

    private enum Keys {
        static let currency = "settings.currencyCode"
        static let rounding = "settings.rounding"
        static let style = "settings.settleUpStyle"
        static let instructions = "settings.paymentInstructions"
        static let appearance = "settings.appearance"
    }
}
