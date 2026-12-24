import Foundation
import SwiftData

enum AppEnvironment {
    /// The app's SwiftData store. `inMemory` for tests and previews,
    /// `url` to open a particular file.
    /// iCloud sync is off for now (docs/ARCHITECTURE.md §10).
    static func makeModelContainer(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        let schema = Schema(versionedSchema: KittySchemaV5.self)
        let configuration = if let url {
            ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        } else {
            Self.configuration(schema, inMemory: inMemory)
        }
        return try ModelContainer(
            for: schema,
            migrationPlan: KittyMigrationPlan.self,
            configurations: configuration
        )
    }

    /// `groupContainer: .none` keeps the store in the app's own folder. The widget gave the app a shared folder,
    /// and SwiftData moves to one by itself: everyone's hangouts would seem gone after updating.
    static func configuration(_ schema: Schema, inMemory: Bool = false) -> ModelConfiguration {
        ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, groupContainer: .none, cloudKitDatabase: .none)
    }
}
