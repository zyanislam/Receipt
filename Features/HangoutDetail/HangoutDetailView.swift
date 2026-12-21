import SplitKit
import SwiftUI

struct HangoutDetailView: View {
    let hangout: Hangout

    @Environment(AppServices.self) private var services
    @State private var expenseSheet: ExpenseSheet?
    @State private var showingAddPeople = false
    @State private var showingSettings = false
    @State private var showingImage = false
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
        let hasExpenses = !(hangout.expenses ?? []).isEmpty

        List {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                ReceiptCaption(hangout.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
                               + " · " + String(localized: "\(hangout.orderedPeople.count) people"))
                if let note = hangout.note {
                    Text(note)
                        .font(Theme.Font.body)
                        .foregroundStyle(Theme.Color.textSecondary)
                }
            }
            .receiptRow(rule: false)

            if case .failure(let splitError) = calculation {
                Label(SplitErrorText.message(for: splitError, in: hangout), systemImage: "exclamationmark.triangle")
                    .font(Theme.Font.body)
                    .foregroundStyle(Theme.Color.negative)
                    .receiptRow()
            }

            Section {
                ForEach(hangout.orderedExpenses) { expense in
                    Button { expenseSheet = .edit(expense) } label: {
                        ExpenseRow(expense: expense, hangout: hangout)
                    }
                    .buttonStyle(.plain)
                    .receiptRow(rule: false)
                    .swipeActions {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            do { try services.hangouts.delete(expense) } catch { self.error = error }
                        }
                    }
                }
                if !hasExpenses {
                    Text("Nothing yet. Add what was bought and who paid.")
                        .font(Theme.Font.body)
                        .foregroundStyle(Theme.Color.textSecondary)
                        .receiptRow(rule: false)
                }
                VStack(spacing: Theme.Space.s + 2) {
                    DoubleRule()
                    AdaptiveRow {
                        ReceiptCaption("Total", color: Theme.Color.textPrimary)
                    } trailing: {
                        AmountText(money: Money(minor: hangout.totalMinor), formatter: formatter, size: .large)
                    }
                    .accessibilityElement(children: .combine)
                }
                .receiptRow()
            } header: {
                Text("Items").receiptHeader()
            }

            Section {
                ForEach(hangout.orderedPeople) { person in
                    personRow(person, result: result, formatter: formatter)
                }
                Button { showingAddPeople = true } label: {
                    ReceiptCaption("+ Add people", color: Theme.Color.textPrimary)
                        .frame(minHeight: 32)
                }
                .receiptRow(rule: false)
            } header: {
                Text("Shares · tap a name for its rule").receiptHeader()
            }
        }
        .receiptList()
        .navigationTitle(hangout.title)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    ShareLink(item: SummaryFormatter(hangout: hangout, instructions: services.settings.paymentInstructions)
                        .hangoutText(calculation)) {
                        Label("Share as text", systemImage: "text.alignleft")
                    }
                    Button("Share as image", systemImage: "photo") { showingImage = true }
                        .disabled(!hasExpenses)
                } label: {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
            }
            ToolbarItem(placement: .secondaryAction) {
                Button("Hangout settings", systemImage: "slider.horizontal.3") { showingSettings = true }
            }
        }
        .safeAreaInset(edge: .bottom) {
            ReceiptActionBar {
                Button("+ Expense") { expenseSheet = .new }
                    .buttonStyle(hasExpenses ? .receiptOutline : .receipt)
                if hasExpenses {
                    NavigationLink {
                        SettleView(hangout: hangout)
                    } label: {
                        Text(result?.isSettled == true ? String(localized: "Square ✓") : String(localized: "Settle up →"))
                    }
                    .buttonStyle(.receipt)
                }
            }
        }
        .sheet(isPresented: $showingImage) {
            ShareImageSheet(hangout: hangout)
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
        let net = result?.net[member] ?? .zero
        let nightRules = services.hangouts.hangoutRules(in: hangout)[person.id] ?? MemberRules()
        let summary = RuleText(hangout: hangout).summary(nightRules, scope: .hangout)
        let paid = result?.paid[member] ?? .zero
        let settled = !(hangout.expenses ?? []).isEmpty && result.map { $0.isSettled(member) } == true
        let detail = [summary,
                      paid.isPositive ? String(localized: "Paid \(formatter.string(paid))") : nil,
                      settled ? String(localized: "Square") : nil]
            .compactMap { $0 }.joined(separator: " · ")

        return NavigationLink {
            BreakdownView(hangout: hangout, person: person)
        } label: {
            AdaptiveRow(alignment: .top) {
                PersonLabel(person: person, detail: detail.isEmpty ? nil : detail)
            } trailing: {
                VStack(alignment: .trailing, spacing: 2) {
                    AmountText(money: owes, formatter: formatter, tone: owes.isZero ? .muted : .neutral)
                    if !net.isZero {
                        ReceiptCaption(net.isPositive ? "+" + formatter.string(net) : "−" + formatter.string(-net),
                                       color: net.isPositive ? Theme.Color.positive : Theme.Color.negative)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                [person.displayName,
                 String(localized: "Share \(formatter.string(owes))"),
                 SpokenText.memberNet(net, formatter),
                 detail.isEmpty ? nil : detail]
                    .compactMap { $0 }.joined(separator: ", ")
            )
        }
        .receiptRow(rule: false)
        .swipeActions {
            if services.hangouts.canRemove(person, from: hangout) {
                Button("Remove", systemImage: "person.badge.minus", role: .destructive) {
                    do { try services.hangouts.removeMember(person, from: hangout) } catch { self.error = error }
                }
            }
        }
    }
}

struct ExpenseRow: View {
    let expense: Expense
    let hangout: Hangout

    var body: some View {
        LeaderRow {
            Text("\(Text(expense.title)) \(Text("(\(payer))").foregroundStyle(Theme.Color.textSecondary))")
                .font(Theme.Font.body)
                .foregroundStyle(Theme.Color.textPrimary)
                .lineLimit(2)
        } value: {
            AmountText(money: Money(minor: expense.totalMinor), formatter: hangout.formatter)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(expense.title), \(hangout.formatter.string(Money(minor: expense.totalMinor)))")
        .accessibilityValue(detail)
        .accessibilityHint("Edits this expense")
    }

    private var payer: String {
        hangout.person(expense.payerID)?.displayName ?? String(localized: "Someone")
    }

    private var detail: String {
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
