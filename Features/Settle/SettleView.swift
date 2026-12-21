import SplitKit
import SwiftUI

/// Who pays whom. Checking someone off records their payment; unchecking removes it.
struct SettleView: View {
    let hangout: Hangout

    @Environment(AppServices.self) private var services
    @State private var error: Error?

    var body: some View {
        let calculation = services.hangouts.calculate(hangout)
        let formatter = hangout.formatter
        let payments = (hangout.payments ?? [])
            .filter { $0.kind == .settlement }
            .sorted { $0.paidAt > $1.paidAt }

        List {
            switch calculation {
            case .failure(let splitError):
                Section {
                    Label(SplitErrorText.message(for: splitError, in: hangout), systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Theme.Color.negative)
                }
            case .success(let result):
                if result.transfers.isEmpty {
                    Section {
                        ContentUnavailableView(
                            "Everyone's square",
                            systemImage: "checkmark.seal",
                            description: Text("Nobody owes anything for \(hangout.title).")
                        )
                    }
                } else {
                    Section {
                        ForEach(Array(result.transfers.enumerated()), id: \.offset) { _, transfer in
                            SelectableRow(isOn: false) {
                                do { try services.hangouts.checkOff(transfer, in: hangout) } catch { self.error = error }
                            } label: {
                                TransferLabel(from: transfer.from.rawValue, to: transfer.to.rawValue,
                                              amount: transfer.amount, hangout: hangout, formatter: formatter)
                            }
                            .accessibilityHint("Marks this as paid")
                        }
                    } header: {
                        Text("To pay")
                    } footer: {
                        Text("Tap someone when they've paid.")
                    }
                }
            }

            if !payments.isEmpty {
                Section {
                    ForEach(payments) { payment in
                        SelectableRow(isOn: true) {
                            do { try services.hangouts.undo(payment) } catch { self.error = error }
                        } label: {
                            TransferLabel(from: payment.fromID, to: payment.toID,
                                          amount: Money(minor: payment.amountMinor), hangout: hangout,
                                          formatter: formatter, date: payment.paidAt)
                        }
                        .accessibilityHint("Marks this as not paid")
                    }
                } header: {
                    Text("Paid")
                } footer: {
                    Text("Tap a payment to undo it.")
                }
            }
        }
        .navigationTitle("Settle up")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success, trigger: payments.count)
        .errorAlert($error)
    }
}

/// "Rafi → You · 400".
struct TransferLabel: View {
    let from: UUID
    let to: UUID
    let amount: Money
    let hangout: Hangout
    let formatter: MoneyFormatter
    var date: Date?

    var body: some View {
        HStack {
            if let payer = hangout.person(from) {
                PersonLabel(person: payer, detail: detail)
            }
            Spacer()
            AmountText(money: amount, formatter: formatter, tone: date == nil ? .neutral : .muted)
        }
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        let receiver = hangout.person(to)
        let name = receiver?.isMe == true ? String(localized: "you") : (receiver?.name ?? String(localized: "someone"))
        if let date {
            return String(localized: "Paid \(name) · \(date.formatted(date: .abbreviated, time: .shortened))")
        }
        return String(localized: "Pays \(name)")
    }
}
