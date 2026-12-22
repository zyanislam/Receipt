import SwiftData

/// Version 2 of the on-device schema: adds `Person.email`. Models are nested here so later versions
/// can migrate from them; app code uses the typealiases below. To change a model, freeze this
/// version in its own file first, the way SchemaV1.swift is.
///
/// CloudKit-ready: every attribute has a default, no unique constraints,
/// every relationship optional with an inverse. Keep it that way.
enum KittySchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)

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
    static var schemas: [any VersionedSchema.Type] { [KittySchemaV1.self, KittySchemaV2.self] }
    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: KittySchemaV1.self, toVersion: KittySchemaV2.self)]
    }
}

typealias Person = KittySchemaV2.Person
typealias FriendGroup = KittySchemaV2.FriendGroup
typealias GroupMembership = KittySchemaV2.GroupMembership
typealias Hangout = KittySchemaV2.Hangout
typealias Membership = KittySchemaV2.Membership
typealias Expense = KittySchemaV2.Expense
typealias RuleRecord = KittySchemaV2.RuleRecord
typealias Payment = KittySchemaV2.Payment
