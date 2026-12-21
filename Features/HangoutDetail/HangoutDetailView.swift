import SplitKit
import SwiftUI

struct HangoutDetailView: View {
    let hangout: Hangout

    @Environment(AppServices.self) private var services
    @State private var expenseSheet: ExpenseSheet?
    @State private var showingAddPeople = false
    @State private var showingSettings = false
    @State private var error: Error?

    enum ExpenseSheet: Identifiable {
        case new
        case edit(Expense)

        var id: String {
            switch self {
            case .new: "new"
            case .edit(let expense): expense.id.uuidString
            }
        }
    }

    var body: some View {
        let calculation = services.hangouts.calculate(hangout)
        let result = try? calculation.get()
        let formatter = hangout.formatter

        List {
            Section {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    AmountText(money: Money(minor: hangout.totalMinor), formatter: formatter, size: .large)
                    Text(hangout.date.formatted(date: .complete, time: .omitted))
                        .font(Theme.Font.subheadline)
                        .foregroundStyle(Theme.Color.textSecondary)
                    if let note = hangout.note {
                        Text(note)
                            .font(Theme.Font.subheadline)
                            .foregroundStyle(Theme.Color.textSecondary)
                    }
                }
                .padding(.vertical, Theme.Space.s)
                .accessibilityElement(children: .combine)
            }

            if case .failure(let splitError) = calculation {
                Section {
                    Label(SplitErrorText.message(for: splitError, in: hangout), systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Theme.Color.negative)
                }
            }

            Section("People") {
                ForEach(hangout.orderedPeople) { person in
                    personRow(person, result: result, formatter: formatter)
                }
                Button("Add people", systemImage: "person.badge.plus") { showingAddPeople = true }
            }

            Section("Expenses") {
                ForEach(hangout.orderedExpenses) { expense in
                    Button { expenseSheet = .edit(expense) } label: {
                        ExpenseRow(expense: expense, hangout: hangout)
                    }
                    .buttonStyle(.plain)
                    .swipeActions {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            do { try services.hangouts.delete(expense) } catch { self.error = error }
                        }
                    }
                }
                Button("Add expense", systemImage: "plus") { expenseSheet = .new }
            }

            if !(hangout.expenses ?? []).isEmpty {
                Section {
                    NavigationLink {
                        SettleView(hangout: hangout)
                    } label: {
                        Label(settleTitle(result), systemImage: result?.isSettled == true ? "checkmark.seal" : "arrow.left.arrow.right")
                    }
                }
            }
        }
        .navigationTitle(hangout.title)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add expense", systemImage: "plus") { expenseSheet = .new }
            }
            ToolbarItem(placement: .secondaryAction) {
                ShareLink(item: SummaryFormatter(hangout: hangout, instructions: services.settings.paymentInstructions)
                    .hangoutText(calculation)) {
                    Label("Share summary", systemImage: "square.and.arrow.up")
                }
            }
            ToolbarItem(placement: .secondaryAction) {
                Button("Hangout settings", systemImage: "slider.horizontal.3") { showingSettings = true }
            }
        }
        .sheet(isPresented: $showingSettings) {
            HangoutSettingsView(hangout: hangout)
        }
        .sheet(item: $expenseSheet) { sheet in
            switch sheet {
            case .new:
                ExpenseEditorView(model: ExpenseEditorModel(hangout: hangout, expense: nil, service: services.hangouts))
            case .edit(let expense):
                ExpenseEditorView(model: ExpenseEditorModel(hangout: hangout, expense: expense, service: services.hangouts))
            }
        }
        .sheet(isPresented: $showingAddPeople) {
            AddPeopleView(hangout: hangout)
        }
        .errorAlert($error)
    }

    private func personRow(_ person: Person, result: HangoutResult?, formatter: MoneyFormatter) -> some View {
        let member = MemberID(person.id)
        let owes = result?.responsibility[member] ?? .zero
        let nightRules = services.hangouts.hangoutRules(in: hangout)[person.id] ?? MemberRules()
        let summary = RuleText(hangout: hangout).summary(nightRules, scope: .hangout)
        let settled = !(hangout.expenses ?? []).isEmpty && result.map { $0.isSettled(member) } == true
        let detail = [summary, settled ? String(localized: "Square") : nil].compactMap { $0 }.joined(separator: " · ")

        return NavigationLink {
            BreakdownView(hangout: hangout, person: person)
        } label: {
            HStack {
                PersonLabel(person: person, detail: detail.isEmpty ? nil : detail)
                Spacer()
                AmountText(money: owes, formatter: formatter, tone: owes.isZero ? .muted : .neutral)
            }
            .accessibilityElement(children: .combine)
        }
        .swipeActions {
            if services.hangouts.canRemove(person, from: hangout) {
                Button("Remove", systemImage: "person.badge.minus", role: .destructive) {
                    do { try services.hangouts.removeMember(person, from: hangout) } catch { self.error = error }
                }
            }
        }
    }

    private func settleTitle(_ result: HangoutResult?) -> String {
        guard let result else { return String(localized: "Settle up") }
        if result.isSettled { return String(localized: "Everyone's square") }
        return String(localized: "Settle up · \(result.transfers.count) to pay")
    }
}

struct ExpenseRow: View {
    let expense: Expense
    let hangout: Hangout

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(expense.title)
                    .font(Theme.Font.body)
                Text(detail)
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Color.textSecondary)
            }
            Spacer()
            AmountText(money: Money(minor: expense.totalMinor), formatter: hangout.formatter)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        let payer = hangout.person(expense.payerID)?.displayName ?? String(localized: "Someone")
        let sharing = expense.participantIDs.isEmpty ? hangout.memberIDs.count : expense.participantIDs.count
        return String(localized: "\(payer) paid · split \(sharing) ways")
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
    let hangout = try! container.mainContext.fetch(.init(predicate: nil as Predicate<Hangout>?)).first!
    NavigationStack { HangoutDetailView(hangout: hangout) }
        .environment(services)
        .modelContainer(container)
}
