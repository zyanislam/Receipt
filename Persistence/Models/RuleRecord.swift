import Foundation
import SwiftData

extension KittySchemaV5 {
    /// A stored split rule. Flat on purpose (easy to query and migrate);
    /// mapped to `SplitKit.Rule` before calculating.
    @Model
    final class RuleRecord {
        enum Kind: String, CaseIterable, Sendable {
            case excluded, fixed, fixedForHangout, extra, weight, coveredBy
        }

        enum Scope: String, Sendable {
            case hangout, expense
        }

        var id: UUID = UUID()
        var kindRaw: String = Kind.excluded.rawValue
        var scopeRaw: String = Scope.expense.rawValue
        var memberID: UUID = UUID()
        var amountMinor: Int64?
        var title: String?
        var weightHundredths: Int?
        var covererID: UUID?
        var trackIOU: Bool = false

        /// Set for hangout-scope rules.
        var hangout: Hangout?
        /// Set for expense-scope rules.
        var expense: Expense?

        var kind: Kind {
            get { Kind(rawValue: kindRaw) ?? .excluded }
            set { kindRaw = newValue.rawValue }
        }

        var scope: Scope {
            get { Scope(rawValue: scopeRaw) ?? .expense }
            set { scopeRaw = newValue.rawValue }
        }

        init(kind: Kind, scope: Scope, memberID: UUID) {
            self.kindRaw = kind.rawValue
            self.scopeRaw = scope.rawValue
            self.memberID = memberID
        }
    }
}
