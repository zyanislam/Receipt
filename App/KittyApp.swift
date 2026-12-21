import SwiftData
import SwiftUI

@main
struct KittyApp: App {
    private let modelContainer: ModelContainer

    init() {
        do {
            modelContainer = try AppEnvironment.makeModelContainer()
        } catch {
            fatalError("Could not open the Kitty store: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(modelContainer)
    }
}
