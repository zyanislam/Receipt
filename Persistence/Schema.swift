import SwiftData

/// Version 8 of the on-device schema: a bill can be in another currency. Models are nested here so later versions
/// can migrate from them; app code uses the typealiases below. To change a model, freeze this
/// version in its own file first, the way SchemaV7.swift is.
///
/// CloudKit-ready: every attribute has a default, no unique constraints,
/// every relationship optional with an inverse. Keep it that way.
enum SchemaV8: VersionedSchema {
    static let versionIdentifier = Schema.Version(8, 0, 0)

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
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self, SchemaV5.self, SchemaV6.self, SchemaV7.self, SchemaV8.self] }
    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self),
            .lightweight(fromVersion: SchemaV2.self, toVersion: SchemaV3.self),
            .lightweight(fromVersion: SchemaV3.self, toVersion: SchemaV4.self),
            .lightweight(fromVersion: SchemaV4.self, toVersion: SchemaV5.self),
            .lightweight(fromVersion: SchemaV5.self, toVersion: SchemaV6.self),
            .lightweight(fromVersion: SchemaV6.self, toVersion: SchemaV7.self),
            .lightweight(fromVersion: SchemaV7.self, toVersion: SchemaV8.self),
        ]
    }
}

typealias Person = SchemaV8.Person
typealias FriendGroup = SchemaV8.FriendGroup
typealias GroupMembership = SchemaV8.GroupMembership
typealias Hangout = SchemaV8.Hangout
typealias Membership = SchemaV8.Membership
typealias Expense = SchemaV8.Expense
typealias ExpenseItem = SchemaV8.ExpenseItem
typealias RuleRecord = SchemaV8.RuleRecord
typealias Payment = SchemaV8.Payment
typealias ReceiptRecord = SchemaV8.ReceiptRecord
