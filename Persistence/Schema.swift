import SwiftData

/// Version 4 of the on-device schema: adds `ReceiptRecord`. Models are nested here so later versions
/// can migrate from them; app code uses the typealiases below. To change a model, freeze this
/// version in its own file first, the way SchemaV3.swift is.
///
/// CloudKit-ready: every attribute has a default, no unique constraints,
/// every relationship optional with an inverse. Keep it that way.
enum KittySchemaV4: VersionedSchema {
    static let versionIdentifier = Schema.Version(4, 0, 0)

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
    static var schemas: [any VersionedSchema.Type] { [KittySchemaV1.self, KittySchemaV2.self, KittySchemaV3.self, KittySchemaV4.self] }
    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: KittySchemaV1.self, toVersion: KittySchemaV2.self),
            .lightweight(fromVersion: KittySchemaV2.self, toVersion: KittySchemaV3.self),
            .lightweight(fromVersion: KittySchemaV3.self, toVersion: KittySchemaV4.self),
        ]
    }
}

typealias Person = KittySchemaV4.Person
typealias FriendGroup = KittySchemaV4.FriendGroup
typealias GroupMembership = KittySchemaV4.GroupMembership
typealias Hangout = KittySchemaV4.Hangout
typealias Membership = KittySchemaV4.Membership
typealias Expense = KittySchemaV4.Expense
typealias RuleRecord = KittySchemaV4.RuleRecord
typealias Payment = KittySchemaV4.Payment
typealias ReceiptRecord = KittySchemaV4.ReceiptRecord
