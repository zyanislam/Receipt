import SwiftData
import SwiftUI

@main
struct KittyApp: App {
    private let modelContainer: ModelContainer
    @State private var services: AppServices
    private let notifier: Notifier
    @State private var lockWindow = LockWindow()
    @State private var showsSplash = !ProcessInfo.processInfo.arguments.contains("-ui-testing")

    @Environment(\.scenePhase) private var scenePhase

    init() {
        let isTesting = ProcessInfo.processInfo.arguments.contains("-ui-testing")
        do {
            let container = try AppEnvironment.makeModelContainer(
                inMemory: isTesting
            )
            modelContainer = container
            let services = AppServices(
                context: container.mainContext, mailStore: isTesting ? .inMemory() : .keychain,
                // Tests never see or change this phone's lock, backups or email.
                defaults: isTesting ? UserDefaults(suiteName: "ui-testing.\(UUID().uuidString)")! : .standard
            )
            _services = State(initialValue: services)
            // Set before launch finishes, so tapping a notification can open the app.
            let notifier = Notifier(router: services.router)
            services.mail.onNews = { notifier.post($0) }
            self.notifier = notifier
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
            .onChange(of: services.mail.newCount, initial: true) { _, count in
                if services.mail.isConnected { notifier.showCount(count) }
            }
            .task(id: services.mail.isConnected) {
                if services.mail.isConnected { await notifier.askPermission() }
            }
            .onChange(of: scenePhase, initial: true) { _, phase in
                switch phase {
                case .active: services.lock.returned()
                case .background: services.lock.left()
                default: services.lock.becameInactive()
                }
            }
            .onChange(of: services.lock.isCovered, initial: true) { lockWindow.update(services) }
            .task(id: scenePhase) { await followNews() }
        }
        .modelContainer(modelContainer)
        .backgroundTask(.appRefresh(Notifier.refreshTask)) {
            await services.mail.refresh()
            await updateInBackground()
        }
    }

    /// While the app is open, checks for answers often enough to feel live. When it closes, asks iOS for a turn later.
    private func followNews() async {
        switch scenePhase {
        case .active:
            await services.mail.refresh()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                if !Task.isCancelled && !services.mail.requests.isEmpty { await services.mail.refresh() }
            }
        case .background:
            scheduleIfWaiting()
            await backUp()
        default:
            break
        }
    }

    /// Asks iOS for the few seconds a backup can take after the app has closed.
    private func backUp() async {
        guard services.backups.isOn, services.backups.hasChanges else { return }
        let time = UIApplication.shared.beginBackgroundTask(withName: "backup")
        // Not part of the view's task, which is cancelled if the app is opened again.
        await Task { await services.backups.backUpIfNeeded() }.value
        UIApplication.shared.endBackgroundTask(time)
    }

    private func updateInBackground() {
        notifier.showCount(services.mail.newCount)
        scheduleIfWaiting()
    }

    /// Only while someone still has something to answer.
    private func scheduleIfWaiting() {
        if services.mail.isConnected && !services.mail.requests.isEmpty { notifier.scheduleRefresh() }
    }
}
