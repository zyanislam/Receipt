import Foundation
import SplitKit
import SwiftData

extension SchemaV8 {
    @Model
    final class Expense {
        var id: UUID = UUID()
        var title: String = ""
        /// Final amount paid, tax and tip included, in the hangout's currency. What everything is worked out from.
        var totalMinor: Int64 = 0
        /// The printed total, when the bill was in another currency (SPLIT_RULES.md §12). Both or neither. The rate isn't
        /// stored: it's this against `totalMinor`. Items and calculator inputs are in this currency too.
        var billCurrencyCode: String?
        var billTotalMinor: Int64?
        /// Calculator inputs, kept only so the editor can show them again.
        var subtotalMinor: Int64?
        var taxBasisPoints: Int?
        var tipBasisPoints: Int?
        /// Person id of whoever paid. Defaults to Me when created.
        var payerID: UUID = UUID()
        /// Others who put in, and how much, side by side. `payerID` paid the rest of `totalMinor`. Usually empty.
        var coPayerIDs: [UUID] = []
        var coPayerAmounts: [Int64] = []
        /// Person ids sharing this expense. Empty = every member.
        var participantIDs: [UUID] = []
        var sortIndex: Int = 0
        var createdAt: Date = Date.now

        var hangout: Hangout?

        @Relationship(deleteRule: .cascade, inverse: \RuleRecord.expense)
        var rules: [RuleRecord]? = []

        /// What was on the receipt. Empty for expenses typed in by hand.
        @Relationship(deleteRule: .cascade, inverse: \ExpenseItem.expense)
        var items: [ExpenseItem]? = []
        /// Shares follow who had which item, worked out each time. Off for expenses scanned before 0.19.0: they already
        /// have those parts stored as rules, and using both would charge people twice.
        var itemsDecide: Bool = false

        init(title: String, totalMinor: Int64, payerID: UUID, participantIDs: [UUID] = [], sortIndex: Int = 0) {
            self.title = title
            self.totalMinor = totalMinor
            self.payerID = payerID
            self.participantIDs = participantIDs
            self.sortIndex = sortIndex
        }
    }
}

/// A total as it was printed, in another currency than the hangout's.
struct ForeignBill: Equatable {
    var currencyCode: String
    var total: Money

    var text: String { MoneyFormatter(currencyCode: currencyCode).string(total) }
}

extension SchemaV8.Expense {
    var bill: ForeignBill? {
        get { billCurrencyCode.flatMap { code in billTotalMinor.map { ForeignBill(currencyCode: code, total: Money(minor: $0)) } } }
        set { (billCurrencyCode, billTotalMinor) = (newValue?.currencyCode, newValue?.total.minor) }
    }

    var itemDrafts: [ItemDraft] {
        orderedItems.map { ItemDraft(title: $0.title, amount: Money(minor: $0.amountMinor), memberIDs: $0.memberIDs) }
    }

    /// As they were printed.
    var orderedItems: [ExpenseItem] {
        (items ?? []).sorted { ($0.sortIndex, $0.id.uuidString) < ($1.sortIndex, $1.id.uuidString) }
    }

    /// What others put in, by person.
    var coPayers: [UUID: Int64] {
        get { Dictionary(zip(coPayerIDs, coPayerAmounts)) { $0 + $1 } }
        set {
            // Stored in a fixed order, so the same payers are the same data.
            let sorted = newValue.filter { $0.value > 0 }.sorted { $0.key.uuidString < $1.key.uuidString }
            coPayerIDs = sorted.map(\.key)
            coPayerAmounts = sorted.map(\.value)
        }
    }

    /// "You", "You and Nadia", "You and 2 others".
    var payerNames: String {
        func name(_ id: UUID) -> String { hangout?.person(id)?.displayName ?? String(localized: "Someone") }
        let first = name(payerID)
        let others = (hangout?.memberIDs ?? []).filter { coPayerIDs.contains($0) }
        return switch others.count {
        case 0: first
        case 1: String(localized: "\(first) and \(name(others[0]))")
        default: String(localized: "\(first) and \(others.count) others")
        }
    }
}
