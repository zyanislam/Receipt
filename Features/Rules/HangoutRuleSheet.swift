import SplitKit
import SwiftUI

/// One person's rules for the whole night: not sharing, a fixed total, a weight, or someone paying for them.
struct HangoutRuleSheet: View {
    let hangout: Hangout
    let person: Person

    @Environment(\.dismiss) private var dismiss
    @Environment(AppServices.self) private var services
    @State private var state: RulesFormState
    @State private var error: Error?

    init(hangout: Hangout, person: Person, rules: MemberRules) {
        self.hangout = hangout
        self.person = person
        _state = State(initialValue: RulesFormState(rules, formatter: hangout.formatter))
    }

    var body: some View {
        let formatter = hangout.formatter
        let resolved = state.resolve(formatter: formatter)
        let preview = services.hangouts.previewHangoutRules(resolved.rules, for: person.id, in: hangout)
        let problem: String? = {
            if let problem = resolved.problem { return problem }
            if case .failure(let error) = preview { return SplitErrorText.message(for: error, in: hangout) }
            return nil
        }()

        NavigationStack {
            Form {
                Section {
                    HStack {
                        PersonLabel(person: person, detail: String(localized: "Total tonight"))
                        Spacer()
                        if case .success(let result) = preview {
                            AmountText(money: result.responsibility[MemberID(person.id)] ?? .zero, formatter: formatter)
                        }
                    }
                } footer: {
                    if let problem {
                        Text(problem).foregroundStyle(Theme.Color.negative)
                    }
                }

                MemberRulesForm(
                    state: $state,
                    scope: .hangout,
                    person: person,
                    others: hangout.orderedPeople.filter { $0.id != person.id },
                    formatter: formatter
                )
            }
            .receiptForm()
            .navigationTitle("Rules for the night")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        do {
                            try services.hangouts.saveHangoutRules(resolved.rules, for: person.id, in: hangout)
                            dismiss()
                        } catch {
                            self.error = error
                        }
                    }
                    .disabled(problem != nil)
                }
            }
            .errorAlert($error)
        }
    }
}
