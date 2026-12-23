import Foundation
import Observation
import UIKit

/// Screens that can open from anywhere: the activity list, and a hangout's settle-up page.
@MainActor
@Observable
final class Router {
    struct Settling: Identifiable, Equatable {
        var hangoutID: UUID
        var id: UUID { hangoutID }
    }

    enum Screen: Hashable { case hangouts, people, settings }

    var screen = Screen.hangouts
    var showsActivity = false
    var settling: Settling?

    func showHangouts() { screen = .hangouts }

    /// From a tapped notification. Waits for a sheet that's already open, so a half-written expense isn't lost.
    func settle(_ hangoutID: UUID) {
        showsActivity = false
        if settling?.hangoutID != hangoutID { settling = nil }
        Task {
            while Self.hasSheet && settling == nil { try? await Task.sleep(for: .milliseconds(250)) }
            settling = Settling(hangoutID: hangoutID)
        }
    }

    private static var hasSheet: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }
            .contains { $0.presentedViewController != nil }
    }
}
