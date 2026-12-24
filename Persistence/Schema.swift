import SwiftData

/// Version 6 of the on-device schema: adds `ExpenseItem`. Models are nested here so later versions
/// can migrate from them; app code uses the typealiases below. To change a model, freeze this
/// version in its own file first, the way SchemaV5.swift is.
///
/// CloudKit-ready: every attribute has a default, no unique constraints,
/// every relationship optional with an inverse. Keep it that way.
enum SchemaV6: VersionedSchema {
    static let versionIdentifier = Schema.Version(6, 0, 0)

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

enum MigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self, SchemaV5.self, SchemaV6.self] }
    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self),
            .lightweight(fromVersion: SchemaV2.self, toVersion: SchemaV3.self),
            .lightweight(fromVersion: SchemaV3.self, toVersion: SchemaV4.self),
            .lightweight(fromVersion: SchemaV4.self, toVersion: SchemaV5.self),
            .lightweight(fromVersion: SchemaV5.self, toVersion: SchemaV6.self),
        ]
    }
}

typealias Person = SchemaV6.Person
typealias FriendGroup = SchemaV6.FriendGroup
typealias GroupMembership = SchemaV6.GroupMembership
typealias Hangout = SchemaV6.Hangout
typealias Membership = SchemaV6.Membership
typealias Expense = SchemaV6.Expense
typealias ExpenseItem = SchemaV6.ExpenseItem
typealias RuleRecord = SchemaV6.RuleRecord
typealias Payment = SchemaV6.Payment
typealias ReceiptRecord = SchemaV6.ReceiptRecord
