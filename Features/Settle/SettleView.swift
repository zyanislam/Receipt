import SplitKit
import SwiftUI

/// Who pays whom. The check mark records a full payment; tapping the row records part of it.
struct SettleView: View {
    let hangout: Hangout

    @Environment(AppServices.self) private var services
    @State private var error: Error?
    @State private var paying: PaymentTarget?

    struct PaymentTarget: Identifiable {
        var transfer: Transfer
        var kind: Payment.Kind
        var id: String { "\(transfer.from.rawValue)-\(transfer.to.rawValue)-\(kind.rawValue)" }
    }

    var body: some View {
        let calculation = services.hangouts.calculate(hangout)
        let formatter = hangout.formatter
        let payments = (hangout.payments ?? []).sorted { $0.paidAt > $1.paidAt }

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
                        ForEach(result.transfers, id: \.self) { transfer in
                            openRow(transfer, kind: .settlement, payments: payments, formatter: formatter)
                        }
                    } header: {
                        Text("To pay")
                    } footer: {
                        Text("Tick someone when they've paid it all, or tap them to record part of it.")
                    }
                }

                if !result.ious.isEmpty {
                    Section {
                        ForEach(result.ious, id: \.self) { transfer in
                            openRow(transfer, kind: .iou, payments: payments, formatter: formatter)
                        }
                    } header: {
                        Text("Between friends")
                    } footer: {
                        Text("What people owe whoever paid for them. Separate from what's owed for the hangout.")
                    }
                }
            }

            if !payments.isEmpty {
                Section {
                    ForEach(payments) { payment in
                        SelectableRow(isOn: true) {
                            undo(payment)
                        } label: {
                            TransferLabel(from: payment.fromID, to: payment.toID,
                                          amount: Money(minor: payment.amountMinor), hangout: hangout,
                                          formatter: formatter, payment: payment)
                        }
                        .accessibilityHint("Marks this as not paid")
                        .swipeActions {
                            Button("Delete", systemImage: "trash", role: .destructive) { undo(payment) }
                        }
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
        .sheet(item: $paying) { target in
            PaymentSheet(hangout: hangout, transfer: target.transfer, kind: target.kind)
        }
        .errorAlert($error)
    }

    private func openRow(_ transfer: Transfer, kind: Payment.Kind, payments: [Payment], formatter: MoneyFormatter) -> some View {
        let paidSoFar = payments
            .filter { $0.kind == kind && $0.fromID == transfer.from.rawValue && $0.toID == transfer.to.rawValue }
            .reduce(Money.zero) { $0 + Money(minor: $1.amountMinor) }
        return HStack(spacing: Theme.Space.s + Theme.Space.xs) {
            Button {
                do { try services.hangouts.checkOff(transfer, kind: kind, in: hangout) } catch { self.error = error }
            } label: {
                SelectionMark(isOn: false)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Mark as paid in full")

            Button { paying = PaymentTarget(transfer: transfer, kind: kind) } label: {
                TransferLabel(from: transfer.from.rawValue, to: transfer.to.rawValue, amount: transfer.amount,
                              hangout: hangout, formatter: formatter, paidSoFar: paidSoFar)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Records a payment")
        }
    }

    private func undo(_ payment: Payment) {
        do { try services.hangouts.undo(payment) } catch { self.error = error }
    }
}

/// "Rafi · Pays you · 400", or a recorded payment with how and when.
struct TransferLabel: View {
    let from: UUID
    let to: UUID
    let amount: Money
    let hangout: Hangout
    let formatter: MoneyFormatter
    var paidSoFar: Money = .zero
    var payment: Payment?

    var body: some View {
        HStack {
            if let payer = hangout.person(from) {
                PersonLabel(person: payer, detail: detail)
            }
            Spacer()
            AmountText(money: amount, formatter: formatter, tone: payment == nil ? .neutral : .muted)
        }
        .accessibilityElement(children: .combine)
    }

    private var receiverName: String {
        let receiver = hangout.person(to)
        return receiver?.isMe == true ? String(localized: "you") : (receiver?.name ?? String(localized: "someone"))
    }

    private var detail: String {
        if let payment {
            var parts = [String(localized: "Paid \(receiverName)"), payment.paidAt.formatted(date: .abbreviated, time: .omitted)]
            if payment.kind == .iou { parts.append(String(localized: "between friends")) }
            if let method = payment.method { parts.append(method) }
            if let note = payment.note { parts.append(note) }
            return parts.joined(separator: " · ")
        }
        if paidSoFar.isPositive {
            return String(localized: "Pays \(receiverName) · \(formatter.string(paidSoFar)) paid so far")
        }
        return String(localized: "Pays \(receiverName)")
    }
}
