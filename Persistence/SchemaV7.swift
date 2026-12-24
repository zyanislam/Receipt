import Foundation
import SwiftData

/// Version 7, as it shipped in 0.19: items know who had them. Frozen: never edit it, or phones that still have it
/// can't be updated. The app uses the current version; this is only for migrating.
enum SchemaV7: VersionedSchema {
    static let versionIdentifier = Schema.Version(7, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            Person.self,
            FriendGroup.self,
            GroupMembership.self,
            Hangout.self,
            Membership.self,
            Expense.self,
            ExpenseItem.self,
            RuleRecord.self,
            Payment.self,
            ReceiptRecord.self,
        ]
    }
}

extension SchemaV7 {
    @Model
    final class Person {
        var id: UUID = UUID()
        var name: String = ""
        var emoji: String?
        var email: String?
        @Attribute(.externalStorage) var photo: Data?
        var colorSeed: Int = 0
        var isMe: Bool = false
        var isArchived: Bool = false
        var createdAt: Date = Date.now

        @Relationship(deleteRule: .cascade, inverse: \Membership.person)
        var memberships: [Membership]? = []

        @Relationship(deleteRule: .cascade, inverse: \GroupMembership.person)
        var groupMemberships: [GroupMembership]? = []

        init() {}
    }
}

extension SchemaV7 {
    @Model
    final class FriendGroup {
        var id: UUID = UUID()
        var name: String = ""
        var createdAt: Date = Date.now

        @Relationship(deleteRule: .cascade, inverse: \GroupMembership.group)
        var memberships: [GroupMembership]? = []

        init() {}
    }

    @Model
    final class GroupMembership {
        var sortIndex: Int = 0
        var person: Person?
        var group: FriendGroup?

        init() {}
    }
}

extension SchemaV7 {
    @Model
    final class Hangout {
        var id: UUID = UUID()
        var title: String = ""
        var date: Date = Date.now
        var currencyCode: String = "USD"
        var roundingUnitMinor: Int64 = 1
        var settlementStyle: String = "simplified"
        var note: String?
        var isArchived: Bool = false
        var createdAt: Date = Date.now
        var updatedAt: Date = Date.now

        @Relationship(deleteRule: .cascade, inverse: \Membership.hangout)
        var memberships: [Membership]? = []

        @Relationship(deleteRule: .cascade, inverse: \Expense.hangout)
        var expenses: [Expense]? = []

        @Relationship(deleteRule: .cascade, inverse: \RuleRecord.hangout)
        var rules: [RuleRecord]? = []

        @Relationship(deleteRule: .cascade, inverse: \Payment.hangout)
        var payments: [Payment]? = []

        @Relationship(deleteRule: .cascade, inverse: \ReceiptRecord.hangout)
        var receipts: [ReceiptRecord]? = []

        init() {}

    }

    @Model
    final class Membership {
        var sortIndex: Int = 0
        var person: Person?
        var hangout: Hangout?

        init() {}
    }
}

extension SchemaV7 {
    @Model
    final class Expense {
        var id: UUID = UUID()
        var title: String = ""
        var totalMinor: Int64 = 0
        var subtotalMinor: Int64?
        var taxBasisPoints: Int?
        var tipBasisPoints: Int?
        var payerID: UUID = UUID()
        var coPayerIDs: [UUID] = []
        var coPayerAmounts: [Int64] = []
        var participantIDs: [UUID] = []
        var sortIndex: Int = 0
        var createdAt: Date = Date.now

        var hangout: Hangout?

        @Relationship(deleteRule: .cascade, inverse: \RuleRecord.expense)
        var rules: [RuleRecord]? = []

        @Relationship(deleteRule: .cascade, inverse: \ExpenseItem.expense)
        var items: [ExpenseItem]? = []
        var itemsDecide: Bool = false

        init() {}
    }
}

extension SchemaV7 {
    @Model
    final class RuleRecord {

        var id: UUID = UUID()
        var kindRaw: String = "excluded"
        var scopeRaw: String = "expense"
        var memberID: UUID = UUID()
        var amountMinor: Int64?
        var title: String?
        var weightHundredths: Int?
        var covererID: UUID?
        var trackIOU: Bool = false

        var hangout: Hangout?
        var expense: Expense?

        init() {}
    }
}

extension SchemaV7 {
    @Model
    final class Payment {

        var id: UUID = UUID()
        var fromID: UUID = UUID()
        var toID: UUID = UUID()
        var amountMinor: Int64 = 0
        var kindRaw: String = "settlement"
        var method: String?
        var paidAt: Date = Date.now
        var note: String?

        var hangout: Hangout?

        init() {}
    }
}

extension SchemaV7 {
    @Model
    final class ReceiptRecord {
        var id: UUID = UUID()
        var merchant: String = ""
        var text: String = ""
        var totalMinor: Int64 = 0
        var scannedAt: Date = Date.now
        var expenseID: UUID?
        @Attribute(.externalStorage) var photo: Data?

        var hangout: Hangout?

        init() {}
    }
}

extension SchemaV7 {
    @Model
    final class ExpenseItem {
        var id: UUID = UUID()
        var title: String = ""
        var amountMinor: Int64 = 0
        var sortIndex: Int = 0
        var memberIDs: [UUID] = []

        var expense: Expense?

        init() {}
    }
}
