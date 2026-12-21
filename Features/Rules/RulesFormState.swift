import Foundation
import SplitKit

/// What the rule form is editing. Holds text as typed; `resolve` turns it into rules.
struct RulesFormState: Equatable {
    enum ShareKind: Hashable, CaseIterable {
        case equal, weight, fixed, notSharing
    }

    struct ExtraRow: Identifiable, Equatable {
        var id = UUID()
        var title = ""
        var amountText = ""
    }

    var shareKind: ShareKind = .equal
    var weight = 100
    var fixedText = ""
    var extras: [ExtraRow] = []
    var coveredBy: UUID?
    var trackIOU = false

    init(_ rules: MemberRules, formatter: MoneyFormatter) {
        switch rules.share {
        case .equal:
            shareKind = .equal
        case .weight(let hundredths):
            shareKind = .weight
            weight = hundredths
        case .fixed(let amount):
            shareKind = .fixed
            fixedText = formatter.editingString(amount)
        case .notSharing:
            shareKind = .notSharing
        }
        extras = rules.extras.map { ExtraRow(id: $0.id, title: $0.title, amountText: formatter.editingString($0.amount)) }
        coveredBy = rules.coveredBy
        trackIOU = rules.trackIOU
    }

    /// The rules as typed so far, and what's wrong with them if anything.
    /// Unfinished amounts count as zero so the preview keeps working.
    func resolve(formatter: MoneyFormatter) -> (rules: MemberRules, problem: String?) {
        var problem: String?
        var rules = MemberRules(coveredBy: coveredBy, trackIOU: coveredBy != nil && trackIOU)

        switch shareKind {
        case .equal:
            rules.share = .equal
        case .weight:
            rules.share = weight == 100 ? .equal : .weight(hundredths: weight)
        case .fixed:
            if let amount = formatter.money(from: fixedText), !amount.isNegative {
                rules.share = .fixed(amount)
            } else {
                rules.share = .fixed(.zero)
                problem = String(localized: "Enter the fixed amount.")
            }
        case .notSharing:
            rules.share = .notSharing
        }

        for row in extras {
            let title = row.title.trimmingCharacters(in: .whitespacesAndNewlines)
            if title.isEmpty && row.amountText.isEmpty { continue }
            if let amount = formatter.money(from: row.amountText), !amount.isNegative {
                rules.extras.append(MemberRules.Extra(id: row.id, title: title, amount: amount))
            } else {
                problem = problem ?? String(localized: "Enter an amount for \(title.isEmpty ? String(localized: "each item") : title).")
            }
        }
        return (rules, problem)
    }
}
