import Foundation
import SplitKit

/// Plain-language text for engine errors.
@MainActor
enum SplitErrorText {
    static func message(for error: SplitError, in hangout: Hangout) -> String {
        let people = Dictionary(uniqueKeysWithValues: hangout.orderedPeople.map { ($0.id, $0.displayName) })
        let formatter = MoneyFormatter(currencyCode: hangout.currencyCode)
        func name(_ member: MemberID) -> String { people[member.rawValue] ?? String(localized: "Someone") }

        switch error {
        case .overAllocated(_, let by):
            return String(localized: "Fixed amounts and extras are \(formatter.string(by)) more than the total.")
        case .paidTooMuch(_, let by):
            return String(localized: "The others put in \(formatter.string(by)) more than the total.")
        case .nothingLeftToSplit(_, let amount):
            return String(localized: "\(formatter.string(amount)) is left over, but nobody is left to split it.")
        case .adjustmentTooLarge(let member):
            return String(localized: "\(name(member))'s fixed amount is more than everyone else's share.")
        case .coverageCycle(let member):
            return String(localized: "\(name(member)) is covered in a loop. Someone has to actually pay.")
        case .conflictingRules(let member, _):
            return String(localized: "\(name(member)) has rules that can't be combined.")
        case .duplicateRule(let member, _):
            return String(localized: "\(name(member)) has the same rule twice.")
        case .invalidScope(let member, _):
            return String(localized: "A rule for \(name(member)) is set in the wrong place.")
        case .notAParticipant(let member, _):
            return String(localized: "\(name(member)) isn't sharing this expense.")
        case .unknownMember, .duplicateMember, .payerNotMember:
            return String(localized: "Someone in this hangout is missing. Check the people.")
        case .negativeAmount:
            return String(localized: "Amounts can't be negative.")
        case .invalidWeight(let member):
            return String(localized: "\(name(member))'s weight can't be negative.")
        case .invalidRoundingUnit:
            return String(localized: "The rounding setting is invalid.")
        }
    }
}
