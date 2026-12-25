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

    /// Its own id each time, so a sheet that's still closing isn't used again.
    struct Checking: Identifiable, Equatable {
        let id = UUID()
        var billID: UUID
    }

    enum Screen: Hashable { case hangouts, people, settings }

    var screen = Screen.hangouts
    var showsActivity = false
    var settling: Settling?
    /// A bill whose picks a notification was about.
    var checking: Checking?

    func showHangouts() { screen = .hangouts }

    /// From a tapped notification. Waits for a sheet that's already open, so a half-written expense isn't lost.
    func settle(_ hangoutID: UUID) {
        showsActivity = false
        checking = nil
        if settling?.hangoutID != hangoutID { settling = nil }
        Task {
            while Self.hasSheet && settling == nil { try? await Task.sleep(for: .milliseconds(250)) }
            settling = Settling(hangoutID: hangoutID)
        }
    }

    /// The same, for what friends ticked on a bill.
    func check(_ billID: UUID) {
        guard checking?.billID != billID else { return }
        showsActivity = false
        settling = nil
        checking = nil
        Task {
            while Self.hasSheet { try? await Task.sleep(for: .milliseconds(250)) }
            checking = Checking(billID: billID)
        }
    }

    private static var hasSheet: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }
            .contains { $0.presentedViewController != nil }
    }
}
