import SwiftData

/// Version 5 of the on-device schema: adds other payers to `Expense`. Models are nested here so later versions
/// can migrate from them; app code uses the typealiases below. To change a model, freeze this
/// version in its own file first, the way SchemaV4.swift is.
///
/// CloudKit-ready: every attribute has a default, no unique constraints,
/// every relationship optional with an inverse. Keep it that way.
enum KittySchemaV5: VersionedSchema {
    static let versionIdentifier = Schema.Version(5, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            Person.self,
            FriendGroup.self,
            GroupMembership.self,
            Hangout.self,
            Membership.self,
            Expense.self,
            RuleRecord.self,
            Payment.self,
            ReceiptRecord.self,
        ]
    }
}

enum KittyMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [KittySchemaV1.self, KittySchemaV2.self, KittySchemaV3.self, KittySchemaV4.self, KittySchemaV5.self] }
    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: KittySchemaV1.self, toVersion: KittySchemaV2.self),
            .lightweight(fromVersion: KittySchemaV2.self, toVersion: KittySchemaV3.self),
            .lightweight(fromVersion: KittySchemaV3.self, toVersion: KittySchemaV4.self),
            .lightweight(fromVersion: KittySchemaV4.self, toVersion: KittySchemaV5.self),
        ]
    }
}

typealias Person = KittySchemaV5.Person
typealias FriendGroup = KittySchemaV5.FriendGroup
typealias GroupMembership = KittySchemaV5.GroupMembership
typealias Hangout = KittySchemaV5.Hangout
typealias Membership = KittySchemaV5.Membership
typealias Expense = KittySchemaV5.Expense
typealias RuleRecord = KittySchemaV5.RuleRecord
typealias Payment = KittySchemaV5.Payment
typealias ReceiptRecord = KittySchemaV5.ReceiptRecord
