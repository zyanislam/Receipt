import SwiftUI

/// The form sections for one person's rules. Used for one expense and for the whole night.
struct MemberRulesForm: View {
    @Binding var state: RulesFormState
    let scope: RuleRecord.Scope
    let person: Person
    /// People who could pay for them.
    let others: [Person]
    let formatter: MoneyFormatter

    var body: some View {
        Section {
            ForEach(RulesFormState.ShareKind.allCases, id: \.self) { kind in
                SelectableRow(isOn: state.shareKind == kind) {
                    state.shareKind = kind
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title(kind)).font(Theme.Font.body)
                        Text(subtitle(kind))
                            .font(Theme.Font.caption)
                            .foregroundStyle(Theme.Color.textSecondary)
                    }
                }
            }
            switch state.shareKind {
            case .weight:
                Stepper(value: $state.weight, in: 0...1000, step: 50) {
                    LabeledContent("Counts as", value: RuleText.weight(state.weight))
                }
            case .fixed:
                LabeledContent(scope == .expense ? "Pays" : "Pays for the night") {
                    TextField("Amount", text: $state.fixedText, prompt: Text(formatter.string(.zero)))
                        .accessibilityLabel("Amount")
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .font(Theme.Font.amount)
                }
            case .equal, .notSharing:
                EmptyView()
            }
        } header: {
            Text(scope == .expense ? "Their share" : "Their share tonight")
        }

        if scope == .expense {
            Section {
                ForEach($state.extras) { $row in
                    HStack {
                        TextField("Item", text: $row.title, prompt: Text("Cocktail"))
                            .accessibilityLabel("Item")
                        TextField("Amount", text: $row.amountText, prompt: Text(formatter.string(.zero)))
                            .accessibilityLabel("Amount")
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(Theme.Font.amount)
                            .frame(maxWidth: 130)
                    }
                    .swipeActions {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            let id = row.id
                            state.extras.removeAll { $0.id == id }
                        }
                        .tint(Theme.Color.swipeDelete)
                    }
                }
                Button("Add an item", systemImage: "plus") { state.extras.append(.init()) }
            } header: {
                Text("Their own items")
            } footer: {
                Text("Charged to \(person.displayName) alone. The rest is split as usual.")
            }
        }

        Section {
            Picker("Paid for by", selection: $state.coveredBy) {
                Text(person.isMe ? "Yourself" : "Themself").tag(UUID?.none)
                ForEach(others) { other in
                    Text(other.displayName).tag(Optional(other.id))
                }
            }
            if let coverer = others.first(where: { $0.id == state.coveredBy }) {
                Toggle(isOn: $state.trackIOU) {
                    Text("Track what \(person.displayName) owes \(coverer.displayName)")
                }
            }
        } header: {
            Text("Someone else pays for them")
        } footer: {
            Text(scope == .expense
                 ? "Their share still shows separately, but it's added to the other person's total."
                 : "Applies to every expense tonight unless an expense says otherwise.")
        }
    }

    private func title(_ kind: RulesFormState.ShareKind) -> String {
        switch kind {
        case .equal: String(localized: "Equal")
        case .weight: String(localized: "More or less")
        case .fixed: scope == .expense ? String(localized: "Fixed amount") : String(localized: "Fixed for the night")
        case .notSharing: String(localized: "Not sharing")
        }
    }

    private func subtitle(_ kind: RulesFormState.ShareKind) -> String {
        switch kind {
        case .equal:
            String(localized: "An equal part of what's left")
        case .weight:
            String(localized: "A bigger or smaller part, like 2×")
        case .fixed:
            scope == .expense
                ? String(localized: "Pays exactly this; the rest is split")
                : String(localized: "Pays exactly this in total; the others make up the rest")
        case .notSharing:
            scope == .expense
                ? String(localized: "Pays nothing, except their own items")
                : String(localized: "Here, but pays nothing tonight")
        }
    }
}
