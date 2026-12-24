import Foundation
import SplitKit
import SwiftData

extension SchemaV8 {
    /// One line of a receipt, scanned or typed in: what it was and its printed price. It belongs to the expense rather than the
    /// `ReceiptRecord`, so deleting the photo keeps the list. When the expense's `itemsDecide` is on, what people had
    /// decides their share (SPLIT_RULES.md §11); otherwise the list is only shown.
    @Model
    final class ExpenseItem {
        var id: UUID = UUID()
        var title: String = ""
        /// Before tax and tip, as printed, for the whole line. In the bill's currency.
        var amountMinor: Int64 = 0
        var sortIndex: Int = 0
        /// Person ids of who had it, in member order. Empty = everyone.
        var memberIDs: [UUID] = []

        var expense: Expense?

        init(title: String, amountMinor: Int64, sortIndex: Int, memberIDs: [UUID] = []) {
            self.title = title
            self.amountMinor = amountMinor
            self.sortIndex = sortIndex
            self.memberIDs = memberIDs
        }
    }
}

/// One line of a receipt outside the store: what it was, its printed price and who had it.
struct ItemDraft: Equatable {
    var title: String
    var amount: Money
    /// Empty = everyone.
    var memberIDs: [UUID] = []
}
