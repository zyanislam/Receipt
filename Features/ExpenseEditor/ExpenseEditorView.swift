import SwiftUI

struct ExpenseEditorView: View {
    @State var model: ExpenseEditorModel

    @Environment(\.dismiss) private var dismiss
    @State private var error: Error?
    @State private var confirmingDelete = false
    @FocusState private var amountFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Amount", text: $model.amountText, prompt: Text(model.formatter.string(.zero)))
                        .font(Theme.Font.amountLarge)
                        .keyboardType(.decimalPad)
                        .focused($amountFocused)
                    TextField("What was it?", text: $model.title, prompt: Text("Dinner, cab, tickets…"))
                }

                Section("Paid by") {
                    Picker("Paid by", selection: $model.payerID) {
                        ForEach(model.members) { person in
                            Text(person.displayName).tag(person.id)
                        }
                    }
                    .pickerStyle(.menu)
                }

                Section {
                    ForEach(model.members) { person in
                        SelectableRow(isOn: model.participantIDs.contains(person.id)) {
                            model.toggle(person)
                        } label: {
                            HStack {
                                PersonLabel(person: person)
                                Spacer()
                                if let share = model.shares.first(where: { $0.person.id == person.id }) {
                                    AmountText(money: share.amount, formatter: model.formatter, tone: .muted)
                                }
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("Split equally between")
                        Spacer()
                        Button(model.allSelected ? "None" : "Everyone") { model.selectAll() }
                            .font(Theme.Font.caption)
                            .textCase(nil)
                    }
                } footer: {
                    if let problem = model.problem {
                        Text(problem).foregroundStyle(Theme.Color.negative)
                    }
                }

                if !model.isNew {
                    Section {
                        Button("Delete expense", role: .destructive) { confirmingDelete = true }
                    }
                }
            }
            .navigationTitle(model.isNew ? "New expense" : "Edit expense")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!model.canSave)
                }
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

    private func save() {
        do {
            try model.save()
            dismiss()
        } catch {
            self.error = error
        }
    }
}
