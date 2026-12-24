import SplitKit
import SwiftUI

/// One person's rules for the expense being edited. Changes show in the editor straight away
/// and are saved with the expense.
struct ExpenseMemberRuleSheet: View {
    let model: ExpenseEditorModel
    let person: Person

    @Environment(\.dismiss) private var dismiss
    @State private var state: RulesFormState

    init(model: ExpenseEditorModel, person: Person) {
        self.model = model
        self.person = person
        _state = State(initialValue: RulesFormState(model.rules(for: person.id), formatter: model.formatter))
    }

    var body: some View {
        let resolved = state.resolve(formatter: model.formatter)
        NavigationStack {
            Form {
                Section {
                    HStack {
                        PersonLabel(person: person, detail: String(localized: "Share of this expense"))
                        Spacer()
                        AmountText(money: model.share(for: person.id), formatter: model.formatter)
                    }
                } footer: {
                    if let problem = resolved.problem ?? model.problem {
                        Text(problem).foregroundStyle(Theme.Color.negative)
                    }
                }

                let had = model.receiptItems(of: person.id)
                if !had.isEmpty {
                    Section {
                        ForEach(had) { item in
                            LabeledContent(item.title) { AmountText(money: item.amount, formatter: model.formatter) }
                        }
                    } header: {
                        Text(model.isScanned ? "From the receipt" : "What they had")
                    } footer: {
                        Text("With its part of the tax and tip. Change it under Items.")
                    }
                }

                MemberRulesForm(
                    state: $state,
                    scope: .expense,
                    person: person,
                    others: model.members.filter { $0.id != person.id },
                    formatter: model.formatter
                )
            }
            .receiptForm()
            .navigationTitle(person.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset") { state = RulesFormState(MemberRules(), formatter: model.formatter) }
                        .disabled(resolved.rules.isDefault)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onChange(of: state) {
                model.setRules(state.resolve(formatter: model.formatter).rules, for: person.id)
            }
        }
    }
}
