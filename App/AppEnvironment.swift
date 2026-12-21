import SwiftData

enum AppEnvironment {
    /// The app's SwiftData store. `inMemory` for tests and previews.
    /// iCloud sync is off for now (docs/ARCHITECTURE.md §9).
    static func makeModelContainer(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema(versionedSchema: KittySchemaV1.self)
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            cloudKitDatabase: .none
        )
        return try ModelContainer(
            for: schema,
            migrationPlan: KittyMigrationPlan.self,
            configurations: configuration
        )
    }
}
