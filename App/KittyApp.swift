import SwiftData
import SwiftUI

@main
struct KittyApp: App {
    private let modelContainer: ModelContainer
    @State private var services: AppServices
    @State private var showsSplash = !ProcessInfo.processInfo.arguments.contains("-ui-testing")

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
            ZStack {
                RootView()
                if showsSplash {
                    SplashView { showsSplash = false }
                        .zIndex(1)
                }
            }
            .environment(services)
        }
        .modelContainer(modelContainer)
    }
}
