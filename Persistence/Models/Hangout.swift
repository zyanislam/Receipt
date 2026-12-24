import Foundation
import SwiftData

extension SchemaV8 {
    /// One outing. Stores facts only: shares, balances and transfers are computed by SplitKit.
    @Model
    final class Hangout {
        var id: UUID = UUID()
        var title: String = ""
        var date: Date = Date.now
        /// ISO 4217 code. Balances are in this; a single bill can be printed in another (`Expense.bill`).
        var currencyCode: String = "USD"
        /// See docs/SPLIT_RULES.md §1. 1 = 0.01, 100 = 1, 1000 = 10 (for a 2-decimal currency).
        var roundingUnitMinor: Int64 = 1
        /// "simplified" or "direct".
        var settlementStyle: String = "simplified"
        var note: String?
        var isArchived: Bool = false
        var createdAt: Date = Date.now
        var updatedAt: Date = Date.now

        @Relationship(deleteRule: .cascade, inverse: \Membership.hangout)
        var memberships: [Membership]? = []

        @Relationship(deleteRule: .cascade, inverse: \Expense.hangout)
        var expenses: [Expense]? = []

        /// Hangout-scope rules only. Expense rules hang off their expense.
        @Relationship(deleteRule: .cascade, inverse: \RuleRecord.hangout)
        var rules: [RuleRecord]? = []

        @Relationship(deleteRule: .cascade, inverse: \Payment.hangout)
        var payments: [Payment]? = []

        @Relationship(deleteRule: .cascade, inverse: \ReceiptRecord.hangout)
        var receipts: [ReceiptRecord]? = []

        init(title: String, date: Date = .now, currencyCode: String, roundingUnitMinor: Int64 = 1) {
            self.title = title
            self.date = date
            self.currencyCode = currencyCode
            self.roundingUnitMinor = roundingUnitMinor
        }

        /// Members in their stable order (the split engine's tie-break order).
        var orderedMemberships: [Membership] {
            (memberships ?? []).sorted { $0.sortIndex < $1.sortIndex }
        }
    }

    @Model
    final class Membership {
        var sortIndex: Int = 0
        var person: Person?
        var hangout: Hangout?

        init(person: Person, hangout: Hangout, sortIndex: Int) {
            self.person = person
            self.hangout = hangout
            self.sortIndex = sortIndex
        }
    }
}

extension SchemaV8.Hangout {
    var orderedPeople: [Person] { orderedMemberships.compactMap(\.person) }
    var memberIDs: [UUID] { orderedPeople.map(\.id) }

    var orderedExpenses: [Expense] {
        (expenses ?? []).sorted { ($0.sortIndex, $0.createdAt) < ($1.sortIndex, $1.createdAt) }
    }

    var totalMinor: Int64 { (expenses ?? []).reduce(0) { $0 + $1.totalMinor } }
}
