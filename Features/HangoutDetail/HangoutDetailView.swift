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
    @State private var choosingPayer: Choosing?
    /// Whoever "Who's paying?" came up with, until their bill opens.
    @State private var nextPayer: UUID?
    @State private var error: Error?
    /// The last tab settled here, for the Undo bar.
    @State private var justSettled: JustSettled?
    /// People who just paid.
    @State private var ticked: Set<UUID> = []
    @State private var timesAllSquare = 0

    struct JustSettled {
        var payments: [UUID]
        var message: String
    }

    /// To notice when someone's debt is gone, however it was paid: a swipe, Settle up or an emailed answer.
    private struct Standing: Equatable {
        var owing: Set<UUID>
        var payments: Int
    }

    /// Its own id each time, so it always starts fresh.
    private struct Choosing: Identifiable { let id = UUID() }

    enum ExpenseSheet: Identifiable {
        /// Its own id each time. With the same one, a new bill started while the last was still closing got that one's
        /// contents, and saving it replaced the last bill.
        case new(UUID, payer: UUID? = nil)
        case edit(Expense)

        var id: String {
            switch self {
            case .new(let id, _): id.uuidString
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

            PicksSection(hangout: hangout)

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
                    Button("Who's paying?", systemImage: "dice") { choosingPayer = Choosing() }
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
            VStack(spacing: 0) {
                if let justSettled {
                    UndoBar(message: justSettled.message) { undo(justSettled) }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                ReceiptActionBar {
                    Button(hasExpenses ? "Expense" : "Add expense", systemImage: "plus") { expenseSheet = .new(UUID()) }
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
        }
        .paperFall(timesAllSquare)
        .onChange(of: Standing(owing: Set((result?.transfers ?? []).map(\.from.rawValue)), payments: hangout.payments?.count ?? 0)) { old, new in
            // Not when a bill changed, or was deleted.
            guard result != nil, new.payments > old.payments else { return }
            tick(old.owing.subtracting(new.owing))
            if new.owing.isEmpty && !old.owing.isEmpty { timesAllSquare += 1 }
        }
        .animation(.snappy, value: justSettled?.message)
        .task(id: justSettled?.payments) {
            guard justSettled != nil else { return }
            // Closes a request for what was just marked paid.
            await services.mail.refresh()
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { justSettled = nil }
        }
        .sensoryFeedback(.success, trigger: ticked) { old, new in new.count > old.count }
        .sensoryFeedback(.impact, trigger: hangout.totalMinor)
        .animation(.snappy, value: hangout.totalMinor)
        .animation(.snappy, value: services.mail.requests)
        .animation(.snappy, value: services.mail.asks)
        .sheet(isPresented: $showingImage) {
            ShareImageSheet(hangout: hangout)
        }
        .sheet(isPresented: $showingSettings) {
            HangoutSettingsView(hangout: hangout)
        }
        .sheet(item: $expenseSheet) { sheet in
            Group {
                switch sheet {
                case .new(_, let payer):
                    ExpenseEditorView(model: ExpenseEditorModel(hangout: hangout, expense: nil, service: services.hangouts, payer: payer))
                case .edit(let expense):
                    ExpenseEditorView(model: ExpenseEditorModel(hangout: hangout, expense: expense, service: services.hangouts))
                }
            }
            // A sheet that's opened while it's still closing keeps what was typed in it, unless it's told it's another one.
            .id(sheet.id)
        }
        .sheet(item: $choosingPayer) {
            // One sheet at a time: the bill opens once this one has gone.
            guard let payer = nextPayer else { return }
            nextPayer = nil
            expenseSheet = .new(UUID(), payer: payer)
        } content: { choosing in
            WhoPaysView(model: WhoPaysModel(hangout: hangout, service: services.hangouts)) { nextPayer = $0.id }
                .id(choosing.id)
        }
        .sheet(isPresented: $scanning) {
            ScanView(model: ScanModel(hangout: hangout, service: services.receipts))
        }
        .sheet(isPresented: $showingAddPeople) {
            AddPeopleView(hangout: hangout)
        }
        .errorAlert($error)
    }

    private func settle(_ person: Person, _ amount: Money) {
        do {
            let payments = try services.hangouts.settle(person.id, in: hangout)
            guard !payments.isEmpty else { return }
            let message = person.isMe ? String(localized: "You paid \(hangout.formatter.string(amount))")
                                      : String(localized: "\(person.displayName) paid \(hangout.formatter.string(amount))")
            justSettled = JustSettled(payments: payments.map(\.id), message: message)
            AccessibilityNotification.Announcement(message).post()
        } catch { self.error = error }
    }

    private func undo(_ settled: JustSettled) {
        justSettled = nil
        ticked = []
        do { try services.hangouts.undo(settled.payments, in: hangout) } catch { self.error = error }
    }

    private func tick(_ people: Set<UUID>) {
        guard !people.isEmpty else { return }
        ticked.formUnion(people)
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            ticked.subtract(people)
        }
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

        let toPay = (result?.transfers ?? []).filter { $0.from == member }.map(\.amount).sum()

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
            .paidTick(ticked.contains(person.id))
        }
        .receiptRow(rule: false)
        // Both only repeat what Settle up does.
        .contextMenu {
            if toPay.isPositive {
                Button("Settle \(formatter.string(toPay))", systemImage: "checkmark") { settle(person, toPay) }
            }
        }
        .swipeActions {
            if toPay.isPositive {
                Button("Settle \(formatter.string(toPay))", systemImage: "checkmark") { settle(person, toPay) }
                    .tint(Theme.Color.swipeAction)
            }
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
            Text("\(Text(expense.title)) \(Text("(\([payer, expense.bill?.text].compactMap { $0 }.joined(separator: " · ").replacing(" ", with: "\u{00A0}")))").foregroundStyle(Theme.Color.textSecondary))")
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
