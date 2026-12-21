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
                    ToolbarItem(placement: .primaryAction) {
                        Button("New hangout", systemImage: "plus") { showingNew = true }
                    }
                    ToolbarItem(placement: .secondaryAction) {
                        Toggle("Unpaid only", systemImage: "line.3.horizontal.decrease", isOn: $unpaidOnly)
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
                Label("No hangouts yet", systemImage: "fork.knife")
            } description: {
                Text("Start one when you're out with friends.")
            } actions: {
                Button("New hangout") { showingNew = true }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            let rows = hangouts
                .filter { HangoutSearch.matches($0, query: query) }
                .map { ($0, services.hangouts.status(for: $0)) }
            let open = rows.filter { !$0.1.isSettled }
            let settled = unpaidOnly ? [] : rows.filter { $0.1.isSettled }
            List {
                if open.isEmpty && settled.isEmpty {
                    if query.isEmpty {
                        ContentUnavailableView("All settled", systemImage: "checkmark.seal",
                                               description: Text("Nobody owes anything right now."))
                    } else {
                        ContentUnavailableView.search(text: query)
                    }
                }
                if !open.isEmpty {
                    Section("Open") { ForEach(open, id: \.0.id) { row($0.0, $0.1) } }
                }
                if !settled.isEmpty {
                    Section("Settled") { ForEach(settled, id: \.0.id) { row($0.0, $0.1) } }
                }
            }
        }
    }

    private func row(_ hangout: Hangout, _ status: HangoutStatus) -> some View {
        NavigationLink(value: hangout) {
            HangoutRow(hangout: hangout, status: status)
        }
        .swipeActions {
            Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = hangout }
        }
    }
}

struct HangoutRow: View {
    let hangout: Hangout
    let status: HangoutStatus

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(hangout.title)
                    .font(Theme.Font.headline)
                Text(subtitle)
                    .font(Theme.Font.subheadline)
                    .foregroundStyle(status.hasError ? Theme.Color.negative : Theme.Color.textSecondary)
            }
            Spacer()
            AmountText(money: status.total, formatter: hangout.formatter, tone: status.isSettled ? .muted : .neutral)
        }
        .padding(.vertical, Theme.Space.xs)
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        let date = hangout.date.formatted(date: .abbreviated, time: .omitted)
        if status.hasError { return String(localized: "\(date) · Needs attention") }
        if !status.hasExpenses { return String(localized: "\(date) · No expenses yet") }
        if status.isSettled { return String(localized: "\(date) · Settled") }
        return String(localized: "\(date) · \(status.paid) of \(status.owing) paid")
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
