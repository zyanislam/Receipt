import SwiftUI

struct ExpenseEditorView: View {
    @State var model: ExpenseEditorModel

    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State private var error: Error?
    @State private var link: FriendLink?
    @State private var makingLink = false
    @State private var confirmingDelete = false
    @State private var rulesFor: Person?
    @State private var showsAllItems = false
    @State private var openItem: UUID?
    @State private var showingPhoto = false
    @FocusState private var amountFocused: Bool

    private static let itemsShown = 5

    var body: some View {
        NavigationStack {
            Form {
                amountSection

                if model.cost.isForeign { BillCostFields(cost: model.cost, typeRate: model.typeRate, typeCost: model.typeCost) }

                if model.showsItems { itemsSection }

                paidBySection

                Section {
                    ForEach(model.members) { person in
                        personRow(person)
                    }
                } header: {
                    HStack {
                        Text("Split between \(model.participantIDs.count)")
                        Spacer()
                        Button(model.allSelected ? "None" : "Everyone") { model.selectAll() }
                            .font(Theme.Font.callout)
                            .textCase(nil)
                    }
                } footer: {
                    if let problem = model.problem {
                        Text(problem).foregroundStyle(Theme.Color.negative)
                    } else {
                        Text("Tap someone to give them a fixed amount, their own items, or have someone pay for them.")
                    }
                }

                if !model.isNew {
                    Section {
                        Button("Delete expense", role: .destructive) { confirmingDelete = true }
                    }
                }
            }
            .receiptForm()
            .navigationTitle(model.isNew ? "New expense" : "Edit expense")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                ReceiptActionBar(background: Theme.Color.surface) {
                    Button(model.saveLabel, action: save)
                        .buttonStyle(.receipt)
                        .disabled(!model.canSave)
                        .accessibilityIdentifier("save")
                }
            }
            .sheet(item: $rulesFor) { person in
                ExpenseMemberRuleSheet(model: model, person: person)
            }
            .confirmationDialog("Delete this expense?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete expense", role: .destructive) {
                    do {
                        try model.delete()
                        dismiss()
                    } catch {
                        self.error = error
                    }
                }
            }
            .onAppear { if model.isNew { amountFocused = true } }
            .errorAlert($error)
        }
    }

    @ViewBuilder
    private var amountSection: some View {
        Section {
            if model.usesCalculator {
                LabeledContent("Subtotal") {
                    HStack {
                        TextField("Subtotal", text: $model.subtotalText, prompt: Text(model.billFormatter.string(.zero)))
                            .accessibilityLabel("Subtotal")
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .focused($amountFocused)
                        currency
                    }
                }
                percentField("Tax", text: $model.taxText)
                percentField("Tip", text: $model.tipText)
                LabeledContent("Total") {
                    AmountText(money: model.billAmount ?? .zero, formatter: model.billFormatter)
                }
            } else {
                HStack {
                    TextField("Amount", text: $model.amountText, prompt: Text(model.billFormatter.string(.zero)))
                        .accessibilityLabel("Amount")
                        .font(Theme.Font.amountLarge)
                        .keyboardType(.decimalPad)
                        .focused($amountFocused)
                    currency
                }
                .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
            }
            TextField("What was it?", text: $model.title, prompt: Text("Dinner, cab, tickets…"))
                .accessibilityLabel("What was it?")
            if !model.titleSuggestions.isEmpty {
                ChipRow {
                    ForEach(model.titleSuggestions, id: \.self) { suggestion in
                        Button(suggestion) { model.title = suggestion }
                            .buttonStyle(.receiptChip())
                    }
                }
            }
            Toggle("Add tax and tip", isOn: Binding(get: { model.usesCalculator }, set: { model.setUsesCalculator($0) }))
            if model.canStartItems {
                Button("Add items", systemImage: "list.bullet") { openItem = model.addItem() }
                    .accessibilityHint("Splits by who had what")
            }
        } footer: {
            if model.usesCalculator {
                Text("Tax and tip are worked out on the subtotal.")
            }
        }
    }

    private var currency: some View {
        CurrencyChip(code: model.cost.currencyCode, likely: model.likelyCurrencies, onPick: model.setCurrency)
    }

    /// What was on the receipt, or typed in. A long one starts folded, so who paid isn't far down.
    private var itemsSection: some View {
        let folds = model.items.count > Self.itemsShown + 1 && !showsAllItems
        return Section {
            ForEach($model.items) { $item in
                if !folds || model.items.prefix(Self.itemsShown).contains(where: { $0.id == item.id }) { itemRow($item) }
            }
            if folds {
                Button("Show all \(model.items.count)") { showsAllItems = true }
            } else {
                if let rest = model.besidesItems {
                    LabeledContent(rest.isNegative ? "Discount and other" : "Tax, tip and other") {
                        AmountText(money: rest, formatter: model.billFormatter, tone: .muted)
                    }
                    .foregroundStyle(Theme.Color.textSecondary)
                }
                Button("Add an item", systemImage: "plus") { openItem = model.addItem() }
            }
            if let expense = model.expense, services.mail.canAsk(about: expense) { pickRow(expense) }
        } header: {
            HStack {
                Text("Items")
                Spacer()
                if model.receiptPhoto != nil {
                    Button("See the photo") { showingPhoto = true }
                        .font(Theme.Font.callout)
                        .textCase(nil)
                }
            }
        } footer: {
            if let problem = model.itemsProblem {
                Text(problem).foregroundStyle(Theme.Color.negative)
            } else {
                Text(model.itemsDecide
                     ? "Everyone pays for what they had, with its part of the tax and tip. The rest is shared."
                     : "Fixing an item doesn't change who owes what. Tap a person below for that.")
            }
        }
        .animation(.snappy, value: openItem)
        .sheet(isPresented: $showingPhoto) { PhotoSheet(photos: [model.receiptPhoto].compactMap { $0 }) }
    }

    /// Saves first, so friends see what's on screen.
    private func pickRow(_ expense: Expense) -> some View {
        let ask = services.mail.ask(about: expense)
        return Button {
            Task {
                makingLink = true
                defer { makingLink = false }
                do {
                    try model.save()
                    link = try await services.mail.pickLink(for: expense)
                } catch { self.error = error }
            }
        } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(ask == nil ? "Let friends pick" : "Send the link again")
                    ReceiptCaption(ask.map(PicksProgress.text) ?? String(localized: "One link: they tick what they had"))
                }
            } icon: {
                Image(systemName: "checklist")
            }
        }
        .disabled(!model.canSave || makingLink)
        .friendLinkSheet($link)
        // It's saved and sent, so there's nothing left to do here.
        .onChange(of: link) { old, new in if old != nil && new == nil { dismiss() } }
    }

    @ViewBuilder
    private func itemRow(_ item: Binding<ExpenseEditorModel.Item>) -> some View {
        let value = item.wrappedValue
        if openItem == value.id {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                ItemFields(title: item.title, amountText: item.amountText, formatter: model.billFormatter,
                           startsTyping: value.title.isEmpty && value.amountText.isEmpty)
                if model.itemsDecide { WhoHadIt(selection: item.members, members: model.members) }
                HStack {
                    Button("Remove", systemImage: "trash") {
                        openItem = nil
                        model.removeItem(value.id)
                    }
                    .buttonStyle(.receiptChip())
                    Spacer()
                    Button("Done") { openItem = nil }
                        .buttonStyle(.receiptChip())
                }
            }
        } else {
            Button { openItem = value.id } label: {
                LabeledContent {
                    if let price = model.price(of: value) {
                        AmountText(money: price, formatter: model.billFormatter)
                    } else {
                        Text("No price").foregroundStyle(Theme.Color.negative)
                    }
                } label: {
                    Text(value.title.isEmpty ? String(localized: "Item") : value.title)
                    if model.itemsDecide, let who = model.who(had: value) { ReceiptCaption(who) }
                }
                .foregroundStyle(Theme.Color.textPrimary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(model.itemsDecide ? "Fixes its name, its price or who had it" : "Fixes its name or price")
        }
    }

    private var paidBySection: some View {
        Section("Paid by") {
            ChipRow {
                ForEach(model.members) { person in
                    let isOn = model.pays(person)
                    Button(person.displayName) { model.tapPayer(person) }
                        .buttonStyle(.receiptChip(isOn: isOn))
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: model.payers.map(\.id))
            if model.paysTogether && model.payers.count > 1 {
                ForEach(model.payers) { person in
                    if person.id == model.payerID {
                        LabeledContent("\(person.displayName), the rest") {
                            AmountText(money: model.payerRest, formatter: model.formatter,
                                       tone: model.payerRest.isNegative ? .negative : .neutral)
                        }
                    } else {
                        LabeledContent(person.displayName) {
                            TextField("Amount from \(person.displayName)", text: Binding(
                                get: { model.coPayerTexts[person.id] ?? "" },
                                set: { model.setCoPayment($0, for: person.id) }
                            ), prompt: Text(model.formatter.string(model.coPayers?[person.id] ?? .zero)))
                            .font(Theme.Font.amount)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .accessibilityLabel("Amount from \(person.displayName)")
                        }
                    }
                }
            }
            Toggle("Several people paid", isOn: Binding(get: { model.paysTogether }, set: { model.setPaysTogether($0) }))
        }
    }

    private func percentField(_ label: LocalizedStringKey, text: Binding<String>) -> some View {
        LabeledContent(label) {
            HStack(spacing: Theme.Space.xs) {
                TextField(label, text: text, prompt: Text("0"))
                    .accessibilityLabel(label)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                Text("%").foregroundStyle(Theme.Color.textSecondary)
            }
        }
    }

    private func personRow(_ person: Person) -> some View {
        let isOn = model.participantIDs.contains(person.id)
        return HStack(spacing: Theme.Space.s + Theme.Space.xs) {
            Button { model.toggle(person) } label: { SelectionMark(isOn: isOn) }
                .buttonStyle(.plain)
                .accessibilityLabel(isOn ? "Remove \(person.displayName)" : "Include \(person.displayName)")

            Button { rulesFor = person } label: {
                HStack {
                    PersonLabel(person: person, detail: isOn ? model.ruleSummary(for: person.id) : String(localized: "Not part of this"))
                    Spacer()
                    if isOn {
                        if model.amount != nil {
                            AmountText(money: model.share(for: person.id), formatter: model.formatter, tone: .muted)
                        }
                        Image(systemName: "chevron.right")
                            .font(Theme.Font.caption)
                            .foregroundStyle(Theme.Color.textSecondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!isOn)
            .accessibilityHint("Opens \(person.displayName)'s share options")
        }
    }

    private func save() {
        do {
            try model.save()
            dismiss()
        } catch {
            self.error = error
        }
    }
}
