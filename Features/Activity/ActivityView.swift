import SwiftUI
import UIKit
import UserNotifications

/// What friends have answered: payments to confirm first, then everything recent.
struct ActivityView: View {
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State private var error: Error?

    var body: some View {
        let toConfirm = services.mail.toConfirm
        let updates = services.mail.updates
        NavigationStack {
            List {
                if toConfirm.isEmpty && updates.isEmpty && services.mail.picks().isEmpty {
                    ContentUnavailableView("Nothing new", systemImage: "bell",
                                           description: Text("When friends answer, it shows up here."))
                        .receiptRow(rule: false)
                }
                ConfirmSection(error: $error)
                PicksSection()
                if !updates.isEmpty {
                    Section {
                        ForEach(updates, id: \.activity.id) { update in
                            NavigationLink {
                                SettleView(hangout: update.hangout)
                            } label: {
                                row(update.activity, in: update.hangout)
                            }
                            .receiptRow()
                        }
                    } header: {
                        Text("Updates").receiptHeader()
                    }
                }
            }
            .receiptList()
            .animation(.snappy, value: toConfirm.map(\.request))
            .navigationTitle("Activity")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .refreshable { await services.mail.refresh() }
            .errorAlert($error)
        }
        // On leaving, so what's new is still marked while you read.
        .onDisappear { services.mail.activity.markRead() }
    }

    private func row(_ activity: Activity, in hangout: Hangout) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
            Image(systemName: activity.kind.symbol)
                .foregroundStyle(activity.kind == .notYet ? Theme.Color.negative : Theme.Color.positive)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(activity.text(in: hangout))
                    .font(activity.isRead ? Theme.Font.body : Theme.Font.headline)
                    .foregroundStyle(Theme.Color.textPrimary)
                ReceiptCaption("\(hangout.title) · \(activity.date.formatted(.relative(presentation: .named)))")
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(activity.isRead ? "" : String(localized: "New"))
    }
}

private extension Activity.Kind {
    var symbol: String {
        switch self {
        case .saysPaid: "questionmark.circle"
        case .confirmed: "checkmark.circle"
        case .notYet: "exclamationmark.circle"
        }
    }
}

/// Payments friends say they made to you, as cards with the answer right there. Empty when there are none.
struct ConfirmSection: View {
    /// Only this hangout's, or nil for all of them.
    var hangout: Hangout?
    @Binding var error: Error?
    @Environment(AppServices.self) private var services

    var body: some View {
        let waiting = services.mail.toConfirm.filter { hangout == nil || $0.hangout.id == hangout?.id }
        if !waiting.isEmpty {
            Section {
                ForEach(waiting, id: \.request.id) { item in
                    ClaimRow(request: item.request, hangout: item.hangout, formatter: item.hangout.formatter,
                             showsHangout: hangout == nil, error: $error)
                }
            }
            .sensoryFeedback(.warning, trigger: waiting.count) { old, new in new > old }
        }
    }
}

/// The bell in a root screen's navigation bar, with a red dot while something is new.
struct ActivityToolbarItem: ToolbarContent {
    let services: AppServices

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            let count = services.mail.newCount
            Button { services.router.showsActivity = true } label: {
                BellIcon(hasNews: count > 0)
            }
            .accessibilityLabel("Activity")
            .accessibilityValue(count > 0 ? String(localized: "\(count) new") : "")
        }
    }
}

/// Toolbars drop overlays, and use the light-mode version of colours in a palette. So the dot is the
/// symbol's own, and its colours are worked out here for the current mode.
private struct BellIcon: View {
    let hasNews: Bool
    @Environment(\.self) private var environment

    var body: some View {
        if hasNews {
            Image(systemName: "bell.badge")
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color(Theme.Color.alert.resolve(in: environment)),
                                 Color(Theme.Color.textPrimary.resolve(in: environment)))
        } else {
            Image(systemName: "bell")
        }
    }
}

/// Whether pop-ups are on, and the way to change it.
struct NotificationsRow: View {
    @Environment(AppServices.self) private var services
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var isOn: Bool?

    var body: some View {
        Button {
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
        } label: {
            LabeledContent("Notifications", value: isOn.map { $0 ? String(localized: "On") : String(localized: "Off") } ?? "")
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens iPhone Settings")
        .task(id: scenePhase) {
            isOn = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .authorized
        }
    }
}
