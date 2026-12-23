import Foundation
import SwiftData

enum AppEnvironment {
    /// The app's SwiftData store. `inMemory` for tests and previews,
    /// `url` to open a particular file.
    /// iCloud sync is off for now (docs/ARCHITECTURE.md §10).
    static func makeModelContainer(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        let schema = Schema(versionedSchema: KittySchemaV3.self)
        let configuration = if let url {
            ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        } else {
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        }
        return try ModelContainer(
            for: schema,
            migrationPlan: KittyMigrationPlan.self,
            configurations: configuration
        )
    }
}
