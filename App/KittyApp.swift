import SwiftData
import SwiftUI

@main
struct KittyApp: App {
    private let modelContainer: ModelContainer
    @State private var services: AppServices

    init() {
        do {
            let container = try AppEnvironment.makeModelContainer(
                inMemory: ProcessInfo.processInfo.arguments.contains("-ui-testing")
            )
            modelContainer = container
            _services = State(initialValue: AppServices(context: container.mainContext))
        } catch {
            fatalError("Could not open the Kitty store: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(services)
        }
        .modelContainer(modelContainer)
    }
}
