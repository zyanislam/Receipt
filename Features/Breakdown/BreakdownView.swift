import SplitKit
import SwiftUI

/// Why someone owes what they owe: every line, grouped by expense, plus their rules for the night.
struct BreakdownView: View {
    let hangout: Hangout
    let person: Person

    @Environment(AppServices.self) private var services
    @State private var editingRules = false

    var body: some View {
        let member = MemberID(person.id)
        let formatter = hangout.formatter
        let text = RuleText(hangout: hangout)
        let calculation = services.hangouts.calculate(hangout)
        let nightRules = services.hangouts.hangoutRules(in: hangout)[person.id] ?? MemberRules()

        List {
            switch calculation {
            case .failure(let error):
                Section {
                    Label(SplitErrorText.message(for: error, in: hangout), systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Theme.Color.negative)
                }
            case .success(let result):
                let lines = result.explanations[member] ?? []
                Section {
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        AmountText(money: result.responsibility[member] ?? .zero, formatter: formatter, size: .large)
                        Text(person.isMe ? "Your share of \(hangout.title)" : "\(person.displayName)'s share of \(hangout.title)")
                            .font(Theme.Font.subheadline)
                            .foregroundStyle(Theme.Color.textSecondary)
                    }
                    .padding(.vertical, Theme.Space.s)
                    .accessibilityElement(children: .combine)
                }

                ForEach(hangout.orderedExpenses) { expense in
                    let expenseLines = lines.filter { $0.expense == ExpenseID(expense.id) }
                    if !expenseLines.isEmpty {
                        Section(expense.title) {
                            ForEach(Array(expenseLines.enumerated()), id: \.offset) { _, line in
                                lineRow(text.line(line.kind, for: person.id), line.amount, formatter)
                            }
                        }
                    }
                }

                let nightLines = lines.filter { $0.expense == nil }
                if !nightLines.isEmpty {
                    Section("Whole night") {
                        ForEach(Array(nightLines.enumerated()), id: \.offset) { _, line in
                            lineRow(text.line(line.kind, for: person.id), line.amount, formatter)
                        }
                    }
                }

                if lines.isEmpty {
                    Section {
                        Text(person.isMe ? "You don't owe anything here." : "\(person.displayName) doesn't owe anything here.")
                            .foregroundStyle(Theme.Color.textSecondary)
                    }
                }

                Section {
                    LabeledContent("Paid for expenses") {
                        AmountText(money: result.paid[member] ?? .zero, formatter: formatter)
                    }
                    LabeledContent("Balance") {
                        balance(result.net[member] ?? .zero, formatter)
                    }
                }
            }

            Section {
                Button { editingRules = true } label: {
                    LabeledContent {
                        Image(systemName: "chevron.right")
                            .font(Theme.Font.caption)
                            .foregroundStyle(Theme.Color.textSecondary)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Rules for the night").foregroundStyle(Theme.Color.textPrimary)
                            Text(text.summary(nightRules, scope: .hangout) ?? String(localized: "Splits equally"))
                                .font(Theme.Font.caption)
                                .foregroundStyle(Theme.Color.textSecondary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } footer: {
                Text("Not sharing tonight, a fixed total, or someone paying for them. Each expense can still have its own rules.")
            }
        }
        .receiptList()
        .navigationTitle(person.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !person.isMe {
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(item: SummaryFormatter(hangout: hangout, instructions: services.settings.paymentInstructions)
                        .personText(person, calculation)) {
                        Label("Send \(person.displayName) their share", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
        .sheet(isPresented: $editingRules) {
            HangoutRuleSheet(hangout: hangout, person: person, rules: nightRules)
        }
    }

    private func lineRow(_ label: String, _ amount: Money, _ formatter: MoneyFormatter) -> some View {
        LabeledContent(label) {
            AmountText(money: amount, formatter: formatter, tone: amount.isNegative ? .muted : .neutral)
        }
    }

    @ViewBuilder
    private func balance(_ net: Money, _ formatter: MoneyFormatter) -> some View {
        if net.isZero {
            Text("Square").foregroundStyle(Theme.Color.textSecondary)
        } else if net.isPositive {
            HStack(spacing: Theme.Space.xs) {
                Text("Gets back").foregroundStyle(Theme.Color.textSecondary)
                AmountText(money: net, formatter: formatter, tone: .positive)
            }
        } else {
            HStack(spacing: Theme.Space.xs) {
                Text("Owes").foregroundStyle(Theme.Color.textSecondary)
                AmountText(money: -net, formatter: formatter, tone: .negative)
            }
        }
    }
}
