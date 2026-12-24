import Foundation
import SplitKit
import SwiftData

/// Scanned receipts: turns a checked one into an expense, and keeps the photo and text as history.
@MainActor
final class ReceiptService {
    private let context: ModelContext
    private let hangouts: HangoutService

    init(context: ModelContext, hangouts: HangoutService) {
        self.context = context
        self.hangouts = hangouts
    }

    /// Saves the expense first: if it can't be calculated, nothing is kept.
    @discardableResult
    func save(_ expense: ExpenseDraft, text: String, photo: Data?, in hangout: Hangout) throws -> ReceiptRecord {
        let saved = try hangouts.save(expense, in: hangout)
        let receipt = ReceiptRecord(merchant: saved.title, text: text, totalMinor: saved.totalMinor)
        receipt.expenseID = saved.id
        receipt.photo = photo
        receipt.hangout = hangout
        context.insert(receipt)
        try context.save()
        return receipt
    }

    func lastRate(from currencyCode: String, in hangout: Hangout) -> ExchangeRate? { hangouts.lastRate(from: currencyCode, in: hangout) }
    func otherCurrencies(in hangout: Hangout) -> [String] { hangouts.otherCurrencies(in: hangout) }

    /// Removes the photo and text. The expense stays.
    func delete(_ receipt: ReceiptRecord) throws {
        context.delete(receipt)
        try context.save()
    }

    /// The expense it became, if that's still there.
    func expense(for receipt: ReceiptRecord) -> Expense? {
        receipt.hangout?.expenses?.first { $0.id == receipt.expenseID }
    }
}
