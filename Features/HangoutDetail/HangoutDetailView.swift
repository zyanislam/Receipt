import SplitKit
import SwiftUI

struct HangoutDetailView: View {
    let hangout: Hangout

    @Environment(AppServices.self) private var services
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var expenseSheet: ExpenseSheet?
    @State private var showingAddPeople = false
    @State private var showingSettings = false
    @State private var showingImage = false
    @State private var scanning = false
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

            ConfirmSection(hangout: hangout, error: $error)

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
                        .tint(Theme.Color.swipeDelete)
                    }
                }
                if !hasExpenses {
                    Text("Nothing yet. Add the first thing someone paid for.")
                        .font(Theme.Font.body)
                        .foregroundStyle(Theme.Color.textSecondary)
                        .receiptRow(rule: false)
                }
                ChipRow {
                    Button("Scan receipts", systemImage: "camera") { scanning = true }
                        .buttonStyle(.receiptChip())
                    if let count = hangout.receipts?.count, count > 0 {
                        NavigationLink {
                            ReceiptsView(hangout: hangout)
                        } label: {
                            Label("Receipts (\(count))", systemImage: "doc.text.image")
                        }
                        .buttonStyle(.receiptChip())
                    }
                }
                .receiptRow(rule: false)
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
                    Label("Add people", systemImage: "person.badge.plus")
                }
                .buttonStyle(.receiptChip())
                .receiptRow(rule: false)
            } header: {
                Text("Shares · tap a name for why").receiptHeader()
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
                Button(hasExpenses ? "Expense" : "Add expense", systemImage: "plus") { expenseSheet = .new }
                    .accessibilityLabel("Add expense")
                    .buttonStyle(hasExpenses ? .receiptOutline : .receipt)
                if hasExpenses {
                    NavigationLink {
                        SettleView(hangout: hangout)
                    } label: {
                        Text(result?.isSettled == true ? String(localized: "All square ✓") : String(localized: "Settle up"))
                    }
                    .buttonStyle(.receipt)
                }
            }
        }
        .sensoryFeedback(.impact, trigger: hangout.totalMinor)
        .animation(.snappy, value: hangout.totalMinor)
        .animation(.snappy, value: services.mail.requests)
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
        .sheet(isPresented: $scanning) {
            ScanView(model: ScanModel(hangout: hangout, service: services.receipts))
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
        let balance = person.isMe ? SpokenText.yourNet(net, formatter) : SpokenText.memberNet(net, formatter)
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
                VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                    AmountText(money: owes, formatter: formatter, tone: owes.isZero ? .muted : .neutral)
                    if let balance {
                        ReceiptCaption(balance,
                                       color: net.isPositive ? Theme.Color.positive : Theme.Color.negative)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                [person.displayName,
                 String(localized: "Share \(formatter.string(owes))"),
                 balance,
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
                .tint(Theme.Color.swipeDelete)
            }
        }
    }
}

struct ExpenseRow: View {
    let expense: Expense
    let hangout: Hangout

    var body: some View {
        LeaderRow {
            Text("\(Text(expense.title)) \(Text("(\([payer, expense.bill?.text].compactMap { $0 }.joined(separator: " · ")))").foregroundStyle(Theme.Color.textSecondary))")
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

    private var payer: String { expense.payerNames }

    private var detail: String {
        let sharing = expense.participantIDs.isEmpty ? hangout.memberIDs.count : expense.participantIDs.count
        let paid = String(localized: "\(payer) paid · split \(sharing) ways")
        return [paid, expense.bill?.text].compactMap { $0 }.joined(separator: " · ")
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
