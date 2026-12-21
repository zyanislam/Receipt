import SplitKit
import SwiftData
import SwiftUI

struct HangoutsView: View {
    @Environment(AppServices.self) private var services
    @Query(filter: #Predicate<Hangout> { !$0.isArchived }, sort: \Hangout.date, order: .reverse)
    private var hangouts: [Hangout]

    @State private var path: [Hangout] = []
    @State private var showingNew = false
    @State private var pendingDelete: Hangout?
    @State private var error: Error?
    @State private var query = ""
    @AppStorage("hangouts.unpaidOnly") private var unpaidOnly = false

    var body: some View {
        NavigationStack(path: $path) {
            content
                .navigationTitle("Hangouts")
                .searchable(text: $query, prompt: "Hangouts or people")
                .toolbar {
                    KittyMarkToolbarItem()
                    ToolbarItem(placement: .primaryAction) {
                        Toggle("Unpaid only", systemImage: "line.3.horizontal.decrease", isOn: $unpaidOnly)
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    if !hangouts.isEmpty {
                        ReceiptActionBar {
                            Button("+ New hangout") { showingNew = true }
                                .buttonStyle(.receipt)
                        }
                    }
                }
                .navigationDestination(for: Hangout.self) { HangoutDetailView(hangout: $0) }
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
            ContentUnavailableView {
                Label("No hangouts yet", systemImage: "receipt")
            } description: {
                Text("Start one when you're out with friends.")
            } actions: {
                Button("+ New hangout") { showingNew = true }
                    .buttonStyle(.receipt)
                    .frame(maxWidth: 240)
            }
            .background(Theme.Color.background)
        } else {
            let rows = hangouts
                .filter { HangoutSearch.matches($0, query: query) }
                .map { ($0, services.hangouts.status(for: $0)) }
            let open = rows.filter { !$0.1.isSettled }
            let settled = unpaidOnly ? [] : rows.filter { $0.1.isSettled }
            let ledger = services.ledger.ledger()
            List {
                if query.isEmpty && (!ledger.owedToMe.isZero || !ledger.iOwe.isZero) {
                    BalanceLines(owedToMe: ledger.owedToMe, iOwe: ledger.iOwe)
                        .receiptRow()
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
        }
    }

    private func row(_ hangout: Hangout, _ status: HangoutStatus) -> some View {
        NavigationLink(value: hangout) {
            HangoutRow(hangout: hangout, status: status)
        }
        .receiptRow()
        .swipeActions {
            Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = hangout }
        }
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
                ReceiptCaption(subtitle, color: status.hasError ? Theme.Color.negative : Theme.Color.textSecondary)
            } trailing: {
                if !status.isSettled && !status.mine.isZero {
                    ReceiptCaption(mine, color: status.mine.isPositive ? Theme.Color.positive : Theme.Color.negative)
                }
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
            parts.append(SpokenText.paidCount(paid: status.paid, of: status.owing))
            if let mine = SpokenText.yourNet(status.mine, hangout.formatter) { parts.append(mine) }
        }
        return parts.joined(separator: ", ")
    }

    private var mine: String {
        status.mine.isPositive
            ? "+" + hangout.formatter.string(status.mine)
            : "−" + hangout.formatter.string(-status.mine)
    }

    private var subtitle: String {
        let date = hangout.date.formatted(.dateTime.day().month(.abbreviated))
        if status.hasError { return String(localized: "\(date) · Needs attention") }
        if !status.hasExpenses { return String(localized: "\(date) · No expenses yet") }
        if status.isSettled { return String(localized: "\(date) · Settled") }
        let boxes = status.owing <= 5
            ? String(repeating: "[x]", count: status.paid) + String(repeating: "[ ]", count: status.owing - status.paid) + " "
            : ""
        return String(localized: "\(date) · \(boxes)\(status.paid)/\(status.owing) paid")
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
