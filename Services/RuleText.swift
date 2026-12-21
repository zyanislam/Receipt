import Foundation
import SplitKit

/// Words for rules and breakdown lines. Kept out of the views so they can be tested.
@MainActor
struct RuleText {
    let hangout: Hangout
    let formatter: MoneyFormatter
    /// Your own name instead of "You", for text that others will read.
    let usesRealNames: Bool

    init(hangout: Hangout, locale: Locale = .current, usesRealNames: Bool = false) {
        self.hangout = hangout
        self.formatter = MoneyFormatter(currencyCode: hangout.currencyCode, locale: locale)
        self.usesRealNames = usesRealNames
    }

    func name(_ id: UUID) -> String {
        guard let person = hangout.orderedPeople.first(where: { $0.id == id }) else { return String(localized: "Someone") }
        return usesRealNames ? person.name : person.displayName
    }

    /// 100 → "1×", 150 → "1.5×".
    static func weight(_ hundredths: Int) -> String {
        let value = Money(minor: Int64(hundredths)).decimal(exponent: 2)
        return value.formatted(.number.precision(.fractionLength(0...2))) + "×"
    }

    /// One line of a person's breakdown.
    func line(_ kind: ExplanationLine.Kind, for person: UUID) -> String {
        switch kind {
        case .equalShare(let among):
            among == 1 ? String(localized: "Whole amount") : String(localized: "Equal share, split \(among) ways")
        case .weightedShare(let hundredths):
            String(localized: "Share at \(Self.weight(hundredths))")
        case .fixed:
            String(localized: "Fixed amount")
        case .extra(let title):
            title.isEmpty ? String(localized: "Extra item") : title
        case .rounding:
            String(localized: "Rounding")
        case .hangoutAdjustment(let member):
            member.rawValue == person
                ? String(localized: "Fixed total for the night")
                : String(localized: "Making up \(name(member.rawValue))'s fixed total")
        case .covering(let member):
            String(localized: "Covering \(name(member.rawValue))")
        case .coveredBy(let member):
            String(localized: "Covered by \(name(member.rawValue))")
        }
    }

    /// A short badge for someone's rules, e.g. "Fixed $600 · Cocktail · Covered by Rafi". Nil when they split equally.
    func summary(_ rules: MemberRules, scope: RuleRecord.Scope) -> String? {
        var parts: [String] = []
        switch rules.share {
        case .equal:
            break
        case .weight(let hundredths):
            parts.append(Self.weight(hundredths))
        case .fixed(let amount):
            parts.append(scope == .expense
                ? String(localized: "Fixed \(formatter.string(amount))")
                : String(localized: "Fixed \(formatter.string(amount)) for the night"))
        case .notSharing:
            parts.append(scope == .expense ? String(localized: "Not sharing") : String(localized: "Not sharing tonight"))
        }
        parts += rules.extras.map { $0.title.isEmpty ? formatter.string($0.amount) : $0.title }
        if let coverer = rules.coveredBy {
            parts.append(String(localized: "Covered by \(name(coverer))"))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
