import Foundation
import SwiftData

extension KittySchemaV2 {
    @Model
    final class Expense {
        var id: UUID = UUID()
        var title: String = ""
        /// Final amount paid, tax and tip included, in minor units.
        var totalMinor: Int64 = 0
        /// Calculator inputs, kept only so the editor can show them again.
        var subtotalMinor: Int64?
        var taxBasisPoints: Int?
        var tipBasisPoints: Int?
        /// Person id of whoever paid. Defaults to Me when created.
        var payerID: UUID = UUID()
        /// Person ids sharing this expense. Empty = every member.
        var participantIDs: [UUID] = []
        var sortIndex: Int = 0
        var createdAt: Date = Date.now

        var hangout: Hangout?

        @Relationship(deleteRule: .cascade, inverse: \RuleRecord.expense)
        var rules: [RuleRecord]? = []

        init(title: String, totalMinor: Int64, payerID: UUID, participantIDs: [UUID] = [], sortIndex: Int = 0) {
            self.title = title
            self.totalMinor = totalMinor
            self.payerID = payerID
            self.participantIDs = participantIDs
            self.sortIndex = sortIndex
        }
    }
}
