import SwiftUI
import UIKit

/// Covers the whole app, sheets and alerts included, which a view inside it can't.
@MainActor
final class LockWindow {
    private var window: UIWindow?

    func update(_ services: AppServices) {
        guard services.lock.isCovered else {
            window?.isHidden = true
            window = nil
            return
        }
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        // A keyboard would float above the cover.
        scene.windows.forEach { $0.endEditing(true) }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.rootViewController = UIHostingController(rootView: LockView().environment(services)
            .preferredColorScheme(services.settings.appearance.colorScheme))
        window.accessibilityViewIsModal = true
        window.isHidden = false
        self.window = window
    }
}

/// Only the mark, exactly where the launch screen has it. Locked, it asks once, and then waits for the button.
struct LockView: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        let lock = services.lock
        ZStack {
            Theme.Color.background
            Image("LaunchMark")
                .accessibilityHidden(true)
        }
        .ignoresSafeArea()
        .overlay(alignment: .bottom) {
            if lock.isLocked {
                VStack(spacing: Theme.Space.m) {
                    Text("Receipt is locked")
                        .font(Theme.Font.body)
                        .foregroundStyle(Theme.Color.textSecondary)
                    Button("Unlock with \(AppLock.method)") { Task { await lock.unlock() } }
                        .buttonStyle(.receipt)
                }
                .padding(Theme.Space.m)
            }
        }
        .task(id: lock.isActive && lock.shouldAsk) {
            if lock.isActive && lock.shouldAsk { await lock.unlock() }
        }
    }
}
