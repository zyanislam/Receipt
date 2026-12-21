import Foundation
import SplitKit

/// Everything that changes one person's share, as the rule sheets edit it.
/// Stored as `RuleRecord`s; the engine sees `SplitKit.Rule`s.
struct MemberRules: Equatable, Sendable {
    enum Share: Equatable, Sendable {
        /// The default: an equal part.
        case equal
        /// A weighted part. 100 = 1×, 200 = 2×.
        case weight(hundredths: Int)
        /// Exactly this amount: for one expense, or for the whole night at hangout scope.
        case fixed(Money)
        /// Pays nothing (except their own extras).
        case notSharing
    }

    struct Extra: Equatable, Identifiable, Sendable {
        var id = UUID()
        var title: String
        var amount: Money

        /// Same item and amount = same rule. The id is only for lists.
        static func == (lhs: Extra, rhs: Extra) -> Bool {
            lhs.title == rhs.title && lhs.amount == rhs.amount
        }
    }

    var share: Share = .equal
    /// Items charged to this person alone. Expense scope only.
    var extras: [Extra] = []
    var coveredBy: UUID?
    var trackIOU = false

    var isDefault: Bool { share == .equal && extras.isEmpty && coveredBy == nil }

    /// Rules for the engine.
    func rules(for member: UUID, scope: RuleRecord.Scope) -> [Rule] {
        let id = MemberID(member)
        var rules: [Rule] = []
        switch share {
        case .equal: break
        case .weight(let hundredths): rules.append(.weight(id, hundredths: hundredths))
        case .fixed(let amount): rules.append(scope == .expense ? .fixed(id, amount) : .fixedForHangout(id, amount))
        case .notSharing: rules.append(.excluded(id))
        }
        if scope == .expense {
            rules += extras.map { .extra(id, title: $0.title, $0.amount) }
        }
        if let coveredBy {
            rules.append(.coveredBy(id, coverer: MemberID(coveredBy), trackIOU: trackIOU))
        }
        return rules
    }

    /// Reads stored records back. Records for other members are ignored.
    init(records: [RuleRecord], member: UUID) {
        for record in records where record.memberID == member {
            switch record.kind {
            case .excluded:
                share = .notSharing
            case .fixed, .fixedForHangout:
                if let amount = record.amountMinor { share = .fixed(Money(minor: amount)) }
            case .weight:
                if let weight = record.weightHundredths { share = .weight(hundredths: weight) }
            case .extra:
                if let amount = record.amountMinor {
                    extras.append(Extra(id: record.id, title: record.title ?? "", amount: Money(minor: amount)))
                }
            case .coveredBy:
                coveredBy = record.covererID
                trackIOU = record.trackIOU
            }
        }
    }

    init(share: Share = .equal, extras: [Extra] = [], coveredBy: UUID? = nil, trackIOU: Bool = false) {
        self.share = share
        self.extras = extras
        self.coveredBy = coveredBy
        self.trackIOU = trackIOU
    }
}

extension RuleRecord {
    /// A record for one engine rule.
    convenience init(_ rule: Rule, scope: Scope) {
        let kind: Kind = switch rule {
        case .excluded: .excluded
        case .fixed: .fixed
        case .fixedForHangout: .fixedForHangout
        case .extra: .extra
        case .weight: .weight
        case .coveredBy: .coveredBy
        }
        self.init(kind: kind, scope: scope, memberID: rule.member.rawValue)
        switch rule {
        case .excluded:
            break
        case .fixed(_, let amount), .fixedForHangout(_, let amount):
            amountMinor = amount.minor
        case .extra(_, let title, let amount):
            self.title = title
            amountMinor = amount.minor
        case .weight(_, let hundredths):
            weightHundredths = hundredths
        case .coveredBy(_, let coverer, let trackIOU):
            covererID = coverer.rawValue
            self.trackIOU = trackIOU
        }
    }
}
