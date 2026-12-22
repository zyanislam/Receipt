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
                        .receiptRow()
                }
            case .success(let result):
                let lines = result.explanations[member] ?? []
                Section {
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        AmountText(money: result.responsibility[member] ?? .zero, formatter: formatter, size: .large)
                        Text(person.isMe ? "Your share of \(hangout.title)" : "\(person.displayName)'s share of \(hangout.title)")
                            .font(Theme.Font.callout)
                            .foregroundStyle(Theme.Color.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                    .receiptRow()
                }

                ForEach(hangout.orderedExpenses) { expense in
                    let expenseLines = lines.filter { $0.expense == ExpenseID(expense.id) }
                    if !expenseLines.isEmpty {
                        Section {
                            ForEach(Array(expenseLines.enumerated()), id: \.offset) { _, line in
                                lineRow(text.line(line.kind, for: person.id), line.amount, formatter)
                            }
                        } header: {
                            Text(expense.title).receiptHeader()
                        }
                    }
                }

                let nightLines = lines.filter { $0.expense == nil }
                if !nightLines.isEmpty {
                    Section {
                        ForEach(Array(nightLines.enumerated()), id: \.offset) { _, line in
                            lineRow(text.line(line.kind, for: person.id), line.amount, formatter)
                        }
                    } header: {
                        Text("Whole night").receiptHeader()
                    }
                }

                if lines.isEmpty {
                    Section {
                        Text(person.isMe ? "You don't owe anything here." : "\(person.displayName) doesn't owe anything here.")
                            .foregroundStyle(Theme.Color.textSecondary)
                            .receiptRow(rule: false)
                    }
                }

                Section {
                    LeaderRow {
                        Text("Paid for expenses")
                    } value: {
                        AmountText(money: result.paid[member] ?? .zero, formatter: formatter)
                    }
                    .receiptRow(rule: false)
                    LeaderRow {
                        Text("Balance")
                    } value: {
                        balance(result.net[member] ?? .zero, formatter)
                    }
                    .receiptRow()
                } header: {
                    Text("Balance").receiptHeader()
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
                            Text("Rules for the night").font(Theme.Font.headline).foregroundStyle(Theme.Color.textPrimary)
                            Text(text.summary(nightRules, scope: .hangout) ?? String(localized: "Splits equally"))
                                .font(Theme.Font.caption)
                                .foregroundStyle(Theme.Color.textSecondary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .receiptRow(rule: false)
                Text("Not sharing tonight, a fixed total, or someone paying for them. Each expense can still have its own rules.")
                    .receiptFooter()
                    .receiptRow(rule: false)
            } header: {
                Text("Exceptions").receiptHeader()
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
        LeaderRow {
            Text(label)
        } value: {
            AmountText(money: amount, formatter: formatter, tone: amount.isNegative ? .muted : .neutral)
        }
        .receiptRow(rule: false)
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
