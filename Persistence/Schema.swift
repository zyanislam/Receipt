import SwiftData

/// Version 3 of the on-device schema: adds `Person.photo`. Models are nested here so later versions
/// can migrate from them; app code uses the typealiases below. To change a model, freeze this
/// version in its own file first, the way SchemaV2.swift is.
///
/// CloudKit-ready: every attribute has a default, no unique constraints,
/// every relationship optional with an inverse. Keep it that way.
enum KittySchemaV3: VersionedSchema {
    static let versionIdentifier = Schema.Version(3, 0, 0)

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
        ]
    }
}

enum KittyMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [KittySchemaV1.self, KittySchemaV2.self, KittySchemaV3.self] }
    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: KittySchemaV1.self, toVersion: KittySchemaV2.self),
            .lightweight(fromVersion: KittySchemaV2.self, toVersion: KittySchemaV3.self),
        ]
    }
}

typealias Person = KittySchemaV3.Person
typealias FriendGroup = KittySchemaV3.FriendGroup
typealias GroupMembership = KittySchemaV3.GroupMembership
typealias Hangout = KittySchemaV3.Hangout
typealias Membership = KittySchemaV3.Membership
typealias Expense = KittySchemaV3.Expense
typealias RuleRecord = KittySchemaV3.RuleRecord
typealias Payment = KittySchemaV3.Payment
