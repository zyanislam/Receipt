import Foundation
import SwiftData

extension KittySchemaV5 {
    /// A scanned receipt, kept as it was: its photo and the text found on it. The numbers that count are on
    /// the expense it became; deleting or changing that leaves the receipt alone.
    @Model
    final class ReceiptRecord {
        var id: UUID = UUID()
        var merchant: String = ""
        /// Everything that could be read, row by row.
        var text: String = ""
        /// What it said was paid, in the hangout's currency.
        var totalMinor: Int64 = 0
        var scannedAt: Date = Date.now
        /// The expense made from it, if that still exists.
        var expenseID: UUID?
        /// A JPEG made by `PhotoData`, without where it was taken.
        @Attribute(.externalStorage) var photo: Data?

        var hangout: Hangout?

        init(merchant: String, text: String, totalMinor: Int64) {
            self.merchant = merchant
            self.text = text
            self.totalMinor = totalMinor
        }
    }
}
