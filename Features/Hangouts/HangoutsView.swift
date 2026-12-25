import SplitKit
import SwiftData
import SwiftUI

struct HangoutsView: View {
    @Environment(AppServices.self) private var services
    @Query(filter: #Predicate<Hangout> { !$0.isArchived }, sort: \Hangout.date, order: .reverse)
    private var hangouts: [Hangout]

    @Query(sort: \Person.name) private var people: [Person]

    @State private var path = NavigationPath()
    @State private var showingNew = false
    @State private var lookingBack: LookBack?
    @State private var pendingDelete: Hangout?
    @State private var error: Error?
    @State private var query = ""
    @AppStorage("hangouts.unpaidOnly") private var unpaidOnly = false

    /// Straight to settling up, from a swipe or long press.
    private struct SettleRoute: Hashable {
        let hangout: Hangout
    }

    private struct SpendingRoute: Hashable {}

    private struct LookBack: Identifiable {
        let summary: YearSummary
        var id: Int { summary.year }
    }

    /// The year to look back on, unless you put it away.
    private var yearSummary: YearSummary? {
        guard let year = YearService.inSeason(), services.settings.hiddenYear < year else { return nil }
        return services.year.summary(of: year)
    }

    var body: some View {
        NavigationStack(path: $path) {
            content
                .toolbar {
                    AppMarkToolbarItem()
                    if !hangouts.isEmpty { SpendingToolbarItem { path.append(SpendingRoute()) } }
                    if services.mail.isConnected { ActivityToolbarItem(services: services) }
                }
                .safeAreaInset(edge: .bottom) {
                    if !hangouts.isEmpty {
                        ReceiptActionBar(background: Theme.Color.surface) {
                            Button("New hangout", systemImage: "plus") { showingNew = true }
                                .buttonStyle(.receipt)
                        }
                    }
                }
                .navigationDestination(for: Hangout.self) { HangoutDetailView(hangout: $0) }
                .navigationDestination(for: Person.self) { PersonDetailView(person: $0) }
                .navigationDestination(for: SpendingRoute.self) { _ in
                    SpendingView { link in
                        switch link {
                        case .hangout(let hangout): path.append(hangout)
                        case .person(let person): path.append(person)
                        }
                    }
                }
                .navigationDestination(for: SettleRoute.self) { SettleView(hangout: $0.hangout) }
                .sheet(item: $lookingBack) { YearView(summary: $0.summary) }
                .sheet(isPresented: $showingNew) {
                    NewHangoutView { path.append($0) }
                }
                .confirmationDialog(
                    "Delete \(pendingDelete?.title ?? "")?",
                    isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                    titleVisibility: .visible,
                    presenting: pendingDelete
                ) { hangout in
                    Button("Delete hangout", role: .destructive) {
                        do { try services.hangouts.delete(hangout) } catch { self.error = error }
                    }
                } message: { _ in
                    Text("Its expenses and payments are deleted too. This can't be undone.")
                }
                .errorAlert($error)
        }
    }

    @ViewBuilder
    private var content: some View {
        if hangouts.isEmpty {
            WelcomeView {
                showingNew = true
            } showSample: {
                do { try services.sample.add() } catch { self.error = error }
            }
        } else {
            let rows = hangouts
                .filter { HangoutSearch.matches($0, query: query) }
                .map { ($0, services.hangouts.status(for: $0)) }
            let open = rows.filter { !$0.1.isSettled }
            let settled = unpaidOnly ? [] : rows.filter { $0.1.isSettled }
            let ledger = services.ledger.ledger()
            List {
                if query.isEmpty {
                    BackupWarning()
                    ConfirmSection(error: $error)
                }
                if query.isEmpty {
                    BalanceSlip(owedToMe: ledger.owedToMe, iOwe: ledger.iOwe)
                        .receiptRow(rule: false)
                    let strip = openWith(ledger)
                    if !strip.isEmpty {
                        PeopleStrip(rows: strip) { path.append($0) }
                            .receiptRow(rule: false, vertical: Theme.Space.xs, horizontal: 0)
                    }
                    if let year = yearSummary {
                        YearInvitation(summary: year) {
                            lookingBack = LookBack(summary: year)
                        } hide: {
                            withAnimation(.snappy) { services.settings.hiddenYear = year.year }
                        }
                        .receiptRow(rule: false, vertical: Theme.Space.xs + 2)
                    }
                }
                if open.isEmpty && settled.isEmpty {
                    Group {
                        if query.isEmpty {
                            ContentUnavailableView("All settled", systemImage: "checkmark.circle",
                                                   description: Text("Nobody owes anything right now."))
                            if unpaidOnly {
                                Button("Show settled") { unpaidOnly = false }
                                    .buttonStyle(.receiptChip())
                                    .frame(maxWidth: .infinity)
                            }
                        } else {
                            ContentUnavailableView.search(text: query)
                        }
                    }
                    .receiptRow(rule: false)
                }
                if !open.isEmpty {
                    Section {
                        ForEach(open, id: \.0.id) { row($0.0, $0.1) }
                    } header: {
                        HStack {
                            Text("Open · \(open.count)").receiptHeader()
                            Spacer()
                            if query.isEmpty && (unpaidOnly || !settled.isEmpty) {
                                Button(unpaidOnly ? "Show settled" : "Hide settled") { unpaidOnly.toggle() }
                                    .font(Theme.Font.callout)
                                    .textCase(nil)
                                    .foregroundStyle(Theme.Color.accent)
                                    .frame(minHeight: Theme.Size.tapTarget)
                                    .contentShape(Rectangle())
                            }
                        }
                    }
                }
                if !settled.isEmpty {
                    Section {
                        ForEach(settled, id: \.0.id) { row($0.0, $0.1) }
                    } header: {
                        Text("Settled · \(settled.count)").receiptHeader()
                    }
                }
            }
            .receiptList(paper: Theme.Color.surface)
            .refreshable { await services.mail.refresh() }
            .animation(.snappy, value: services.mail.requests)
            .animation(.snappy, value: unpaidOnly)
            .navigationTitle("Hangouts")
            .searchable(text: $query, prompt: "Hangouts or people")
        }
    }

    private func row(_ hangout: Hangout, _ status: HangoutStatus) -> some View {
        Button { path.append(hangout) } label: {
            HangoutCard(hangout: hangout, status: status,
                        toConfirm: services.mail.toConfirm.filter { $0.hangout.id == hangout.id }.count)
        }
        .buttonStyle(.plain)
        .receiptRow(rule: false, vertical: Theme.Space.xs + 2)
        .swipeActions {
            Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = hangout }
                .tint(Theme.Color.swipeDelete)
        }
        .swipeActions(edge: .leading) {
            if status.hasExpenses && !status.isSettled { settleButton(hangout).tint(Theme.Color.swipeAction) }
        }
        .contextMenu {
            if status.hasExpenses && !status.isSettled { settleButton(hangout) }
            Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = hangout }
        }
    }

    /// Friends with something open between you: who owes you first, then who you owe.
    private func openWith(_ ledger: Ledger) -> [(person: Person, amount: Amounts, owesYou: Bool)] {
        let sections = PeopleSections(friends: people.filter { !$0.isMe }) { ledger.person($0.id).withMe }
        return sections.owesYou.map { ($0.person, $0.amount, true) } + sections.youOwe.map { ($0.person, $0.amount, false) }
    }

    private func settleButton(_ hangout: Hangout) -> some View {
        Button("Settle up", systemImage: "checkmark") { path.append(SettleRoute(hangout: hangout)) }
    }
}

#Preview {
    let (services, container) = AppServices.preview { people, hangouts in
        let me = try people.ensureMe()
        let ana = try people.add(name: "Ana")
        let rafi = try people.add(name: "Rafi")
        let hangout = try hangouts.create(title: "Dinner", date: .now, people: [me, ana, rafi])
        try hangouts.save(ExpenseDraft(id: UUID(), title: "Dinner", total: .init(minor: 120_000), payerID: me.id,
                                       participantIDs: Set(hangout.memberIDs)), in: hangout)
    }
    HangoutsView()
        .environment(services)
        .modelContainer(container)
}
