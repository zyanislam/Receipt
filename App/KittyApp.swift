import SwiftData
import SwiftUI

@main
struct KittyApp: App {
    private let modelContainer: ModelContainer
    @State private var services: AppServices
    @State private var showsSplash = !ProcessInfo.processInfo.arguments.contains("-ui-testing")

    @Environment(\.scenePhase) private var scenePhase

    init() {
        let isTesting = ProcessInfo.processInfo.arguments.contains("-ui-testing")
        do {
            let container = try AppEnvironment.makeModelContainer(
                inMemory: isTesting
            )
            modelContainer = container
            _services = State(initialValue: AppServices(
                context: container.mainContext, mailStore: isTesting ? .inMemory() : .keychain
            ))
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
            .preferredColorScheme(services.settings.appearance.colorScheme)
            // Pick up friends' answers whenever the app opens.
            .task(id: scenePhase) {
                if scenePhase == .active { await services.mail.refresh() }
            }
        }
        .modelContainer(modelContainer)
    }
}
