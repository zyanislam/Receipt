import SplitKit
import SwiftData
import SwiftUI

struct HangoutsView: View {
    @Environment(AppServices.self) private var services
    @Query(filter: #Predicate<Hangout> { !$0.isArchived }, sort: \Hangout.date, order: .reverse)
    private var hangouts: [Hangout]

    @State private var path = NavigationPath()
    @State private var showingNew = false
    @State private var pendingDelete: Hangout?
    @State private var error: Error?
    @State private var query = ""
    @AppStorage("hangouts.unpaidOnly") private var unpaidOnly = false

    /// Straight to settling up, from a swipe or long press.
    private struct SettleRoute: Hashable {
        let hangout: Hangout
    }

    var body: some View {
        NavigationStack(path: $path) {
            content
                .toolbar {
                    if !hangouts.isEmpty { KittyMarkToolbarItem() }
                    if services.mail.isConnected { ActivityToolbarItem(services: services) }
                }
                .safeAreaInset(edge: .bottom) {
                    if !hangouts.isEmpty {
                        ReceiptActionBar {
                            Button("New hangout", systemImage: "plus") { showingNew = true }
                                .buttonStyle(.receipt)
                        }
                    }
                }
                .navigationDestination(for: Hangout.self) { HangoutDetailView(hangout: $0) }
                .navigationDestination(for: SettleRoute.self) { SettleView(hangout: $0.hangout) }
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
            WelcomeView { showingNew = true }
        } else {
            let rows = hangouts
                .filter { HangoutSearch.matches($0, query: query) }
                .map { ($0, services.hangouts.status(for: $0)) }
            let open = rows.filter { !$0.1.isSettled }
            let settled = unpaidOnly ? [] : rows.filter { $0.1.isSettled }
            let ledger = services.ledger.ledger()
            List {
                if query.isEmpty { ConfirmSection(error: $error) }
                if query.isEmpty && (!ledger.owedToMe.isZero || !ledger.iOwe.isZero) {
                    BalanceLines(owedToMe: ledger.owedToMe, iOwe: ledger.iOwe)
                        .receiptRow()
                }
                if query.isEmpty && (unpaidOnly || !settled.isEmpty) && !(open.isEmpty && !unpaidOnly) {
                    ReceiptChoice(title: String(localized: "Show"), options: [false, true], selection: $unpaidOnly) {
                        $0 ? String(localized: "Unpaid") : String(localized: "All")
                    }
                    .receiptRow(rule: false)
                }
                if open.isEmpty && settled.isEmpty {
                    Group {
                        if query.isEmpty {
                            ContentUnavailableView("All settled", systemImage: "checkmark.seal",
                                                   description: Text("Nobody owes anything right now."))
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
                        Text("Open · \(open.count)").receiptHeader()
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
            .receiptList()
            .refreshable { await services.mail.refresh() }
            .animation(.snappy, value: services.mail.requests)
            .animation(.snappy, value: unpaidOnly)
            .navigationTitle("Hangouts")
            .searchable(text: $query, prompt: "Hangouts or people")
        }
    }

    private func row(_ hangout: Hangout, _ status: HangoutStatus) -> some View {
        NavigationLink(value: hangout) {
            HangoutRow(hangout: hangout, status: status,
                       toConfirm: services.mail.toConfirm.filter { $0.hangout.id == hangout.id }.count)
        }
        .receiptRow()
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

    private func settleButton(_ hangout: Hangout) -> some View {
        Button("Settle up", systemImage: "checkmark") { path.append(SettleRoute(hangout: hangout)) }
    }
}

/// "Owed to you ....... ৳900" and "You owe ....... ৳2,450", across all hangouts.
struct BalanceLines: View {
    let owedToMe: Amounts
    let iOwe: Amounts

    var body: some View {
        VStack(spacing: Theme.Space.s) {
            line("Owed to you", owedToMe, Theme.Color.positive)
            line("You owe", iOwe, Theme.Color.negative)
        }
    }

    private func line(_ title: LocalizedStringKey, _ amounts: Amounts, _ color: Color) -> some View {
        LeaderRow {
            Text(title)
                .font(Theme.Font.subheadline)
                .textCase(.uppercase)
                .foregroundStyle(Theme.Color.textPrimary)
        } value: {
            Text(amounts.isZero ? "0" : amounts.formatted())
                .font(Theme.Font.amountLarge)
                .foregroundStyle(amounts.isZero ? Theme.Color.textSecondary : color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }
}

struct HangoutRow: View {
    let hangout: Hangout
    let status: HangoutStatus
    /// Payments here waiting for your answer.
    var toConfirm = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs + 2) {
            AdaptiveRow {
                Text(hangout.title)
                    .font(Theme.Font.headline)
                    .strikethrough(status.isSettled)
                    .foregroundStyle(status.isSettled ? Theme.Color.textSecondary : Theme.Color.textPrimary)
            } trailing: {
                AmountText(money: status.total, formatter: hangout.formatter, tone: status.isSettled ? .muted : .neutral)
            }
            AdaptiveRow {
                ReceiptCaption(subtitle, color: status.hasError ? Theme.Color.negative : toConfirm > 0 ? Theme.Color.accent : Theme.Color.textSecondary)
            } trailing: {
                if !status.isSettled && !status.mine.isZero {
                    ReceiptCaption(mine, color: status.mine.isPositive ? Theme.Color.positive : Theme.Color.negative)
                }
            }
            if !status.isSettled && status.owing > 0 {
                PaidMeter(paid: status.paid, owing: status.owing)
                    .padding(.top, Theme.Space.xs)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    /// "Dinner, $64.00, 21 Dec, 1 of 3 paid, You're owed $6.00".
    private var spoken: String {
        let date = hangout.date.formatted(.dateTime.day().month(.wide))
        var parts = [hangout.title, hangout.formatter.string(status.total), date]
        if status.hasError {
            parts.append(String(localized: "Needs attention"))
        } else if !status.hasExpenses {
            parts.append(String(localized: "No expenses yet"))
        } else if status.isSettled {
            parts.append(String(localized: "Settled"))
        } else {
            if toConfirm > 0 { parts.append(String(localized: "\(toConfirm) to confirm")) }
            parts.append(SpokenText.paidCount(paid: status.paid, of: status.owing))
            if let mine = SpokenText.yourNet(status.mine, hangout.formatter) { parts.append(mine) }
        }
        return parts.joined(separator: ", ")
    }

    private var mine: String { SpokenText.yourNet(status.mine, hangout.formatter) ?? "" }

    private var subtitle: String {
        let date = hangout.date.formatted(.dateTime.day().month(.abbreviated))
        if status.hasError { return String(localized: "\(date) · Needs attention") }
        if !status.hasExpenses { return String(localized: "\(date) · No expenses yet") }
        if status.isSettled { return String(localized: "\(date) · Settled") }
        if toConfirm > 0 { return String(localized: "\(date) · \(toConfirm) to confirm") }
        return String(localized: "\(date) · \(status.paid)/\(status.owing) paid")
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
