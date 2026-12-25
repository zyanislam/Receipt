import SplitKit
import SwiftUI

/// What friends ticked on one bill: a page of its own, or in a sheet when a notification opened it.
struct PicksPage: View {
    let billID: UUID

    @Environment(AppServices.self) private var services
    /// Kept while it's on screen, also once the answers have been used and it's closing.
    @State private var model: PicksModel?
    @State private var hasLooked = false

    var body: some View {
        Group {
            if let model {
                PicksView(model: model)
            } else if hasLooked {
                ContentUnavailableView("Nothing to check", systemImage: "checklist", description: Text("These picks were already used, or the bill is gone."))
            } else {
                // Something has to be there, or it never appears.
                Theme.Color.surface
            }
        }
        .onAppear {
            guard !hasLooked else { return }
            model = services.mail.picks().first { $0.ask.id == billID }.map { PicksModel($0, hangouts: services.hangouts, mail: services.mail) }
            hasLooked = true
        }
    }
}

/// Tick your own, fix what's wrong, then use it.
private struct PicksView: View {
    let model: PicksModel

    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var open: String?
    @State private var link: FriendLink?
    @State private var working = false
    @State private var confirmingUse = false
    /// Who hadn't picked when you tapped "Use these", so the question doesn't change while you read it.
    @State private var unpicked = ""
    @State private var confirmingStop = false
    @State private var error: Error?

    var body: some View {
        Form {
            Section {
                ForEach(model.rows) { row in
                    if open == row.id { openRow(row) } else { closedRow(row) }
                }
            } header: {
                Text(model.me == nil ? "Who had what" : "Tick what you had")
            } footer: {
                Text("Tap an item to fix who had it. What nobody ticks is shared by everyone.")
            }

            Section {
                ForEach(model.members) { person in
                    AdaptiveRow {
                        PersonLabel(person: person, detail: model.hasAnswered(person) == false ? String(localized: "Hasn't picked yet") : nil)
                    } trailing: {
                        AmountText(money: model.share(of: person), formatter: model.formatter, tone: model.hasAnswered(person) == false ? .muted : .neutral)
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Text("What it comes to")
            } footer: {
                if let problem = model.problem { Text(problem).foregroundStyle(Theme.Color.negative) }
            }

            Section {
                Button("Send the link again", systemImage: "link", action: sendAgain)
                Button("Stop asking", role: .destructive) { confirmingStop = true }
                    .confirmationDialog("Stop asking?", isPresented: $confirmingStop, titleVisibility: .visible) {
                        Button("Stop asking", role: .destructive) {
                            model.stop()
                            close()
                        }
                    } message: {
                        Text("The link stops working and what they ticked is deleted. The bill stays as it was.")
                    }
            }
        }
        .receiptForm()
        .disabled(working)
        .animation(.snappy, value: open)
        .animation(.snappy, value: model.rows)
        .navigationTitle(model.expense.title)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            ReceiptActionBar(background: Theme.Color.surface) {
                Button("Use these") {
                    guard !model.missing.isEmpty else { return use() }
                    unpicked = model.missing.map(\.displayName).formatted(.list(type: .and))
                    confirmingUse = true
                }
                .buttonStyle(.receipt)
                .disabled(!model.canUse)
                .confirmationDialog("Not picked yet: \(unpicked)", isPresented: $confirmingUse, titleVisibility: .visible) {
                    Button("Use these anyway", action: use)
                } message: {
                    Text("Without picks, someone pays only their part of what everyone shares. The link stops working.")
                }
            }
        }
        .friendLinkSheet($link)
        .errorAlert($error)
        .sensoryFeedback(.success, trigger: model.ask.answered) { old, new in new > old }
        .onChange(of: services.mail.asks) { model.update() }
        // At the table, answers should show up as they're given. With the phone locked nobody is looking, so they're news again.
        .task(id: scenePhase == .background) {
            guard scenePhase != .background else { return services.mail.lookingAt = nil }
            services.mail.lookingAt = model.ask.id
            services.mail.markLooked(model.ask.id)
            while !Task.isCancelled {
                await services.mail.refresh()
                try? await Task.sleep(for: .seconds(5))
            }
        }
        .onDisappear { services.mail.lookingAt = nil }
    }

    private func closedRow(_ row: PicksModel.Row) -> some View {
        HStack(spacing: Theme.Space.s + Theme.Space.xs) {
            if model.me != nil {
                let isMine = model.isMine(row)
                Button { model.toggleMine(row) } label: { SelectionMark(isOn: isMine) }
                    .buttonStyle(.plain)
                    .sensoryFeedback(.selection, trigger: isMine)
                    .accessibilityLabel("I had \(row.title)")
                    .accessibilityAddTraits(isMine ? .isSelected : [])
            }
            Button { open = row.id } label: {
                AdaptiveRow {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.title)
                            .font(Theme.Font.headline)
                            .foregroundStyle(Theme.Color.textPrimary)
                        caption(row)
                    }
                } trailing: {
                    AmountText(money: row.amount, formatter: model.billFormatter)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Fixes who had it")
        }
    }

    private func caption(_ row: PicksModel.Row) -> ReceiptCaption {
        if let who = model.who(had: row) { return ReceiptCaption(who, color: Theme.Color.textPrimary) }
        if !row.isOnPage { return ReceiptCaption(String(localized: "Not on their page yet: send the link again")) }
        return ReceiptCaption(model.ask.isComplete ? String(localized: "Nobody ticked it") : String(localized: "Nobody yet"))
    }

    private func openRow(_ row: PicksModel.Row) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            AdaptiveRow {
                Text(row.title).font(Theme.Font.headline)
            } trailing: {
                AmountText(money: row.amount, formatter: model.billFormatter)
            }
            WhoHadIt(selection: Binding(get: { row.members }, set: { model.setMembers($0, of: row.id) }), members: model.members)
            HStack {
                Spacer()
                Button("Done") { open = nil }
                    .buttonStyle(.receiptChip())
            }
        }
    }

    private func use() {
        do {
            try model.use()
            close()
        } catch { self.error = error }
    }

    private func close() {
        dismiss()
        // Takes the page offline.
        Task { await services.mail.refresh() }
    }

    private func sendAgain() {
        Task {
            working = true
            defer { working = false }
            do { link = try await services.mail.pickLink(for: model.expense) } catch { self.error = error }
        }
    }
}

/// Bills friends are picking from, and how far they are. Empty when there are none.
struct PicksSection: View {
    /// Only this hangout's, or nil for all of them.
    var hangout: Hangout?

    @Environment(AppServices.self) private var services

    var body: some View {
        let picks = services.mail.picks(in: hangout)
        if !picks.isEmpty {
            Section {
                ForEach(picks, id: \.ask.id) { pick in
                    NavigationLink { PicksPage(billID: pick.ask.id) } label: { row(pick) }
                        .receiptRow()
                }
            } header: {
                Text("Friends are picking").receiptHeader()
            }
        }
    }

    private func row(_ pick: MailService.Pick) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(pick.expense.title)
                .font(services.mail.isNew(pick.ask) ? Theme.Font.headline : Theme.Font.body)
                .foregroundStyle(Theme.Color.textPrimary)
            ReceiptCaption([PicksProgress.text(pick.ask), hangout == nil ? pick.hangout.title : nil].compactMap { $0 }.joined(separator: " · "))
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(services.mail.isNew(pick.ask) ? String(localized: "New") : "")
        .accessibilityHint("Shows what they ticked")
    }
}

enum PicksProgress {
    /// "2 of 3 have picked".
    static func text(_ ask: BillAsk) -> String {
        ask.isComplete ? String(localized: "Everyone has picked") : String(localized: "\(ask.answered) of \(ask.people.count) have picked")
    }
}
