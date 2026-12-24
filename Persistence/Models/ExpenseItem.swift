import Foundation
import SwiftData

extension SchemaV6 {
    /// One line of a scanned receipt: what it was and its printed price. It belongs to the expense rather than the
    /// `ReceiptRecord`, so deleting the photo keeps the list. Only ever shown: the expense's total and rules decide
    /// who owes what, so a misread price can't change a balance.
    @Model
    final class ExpenseItem {
        var id: UUID = UUID()
        var title: String = ""
        /// Before tax and tip, as printed, for the whole line.
        var amountMinor: Int64 = 0
        var sortIndex: Int = 0

        var expense: Expense?

        init(title: String, amountMinor: Int64, sortIndex: Int) {
            self.title = title
            self.amountMinor = amountMinor
            self.sortIndex = sortIndex
        }
    }
}
