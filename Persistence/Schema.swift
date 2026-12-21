import SwiftData

/// Version 1 of the on-device schema. Models are nested here so later versions
/// can migrate from them; app code uses the typealiases in Models/.
///
/// CloudKit-ready: every attribute has a default, no unique constraints,
/// every relationship optional with an inverse. Keep it that way.
enum KittySchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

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
    static var schemas: [any VersionedSchema.Type] { [KittySchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

typealias Person = KittySchemaV1.Person
typealias FriendGroup = KittySchemaV1.FriendGroup
typealias GroupMembership = KittySchemaV1.GroupMembership
typealias Hangout = KittySchemaV1.Hangout
typealias Membership = KittySchemaV1.Membership
typealias Expense = KittySchemaV1.Expense
typealias RuleRecord = KittySchemaV1.RuleRecord
typealias Payment = KittySchemaV1.Payment
