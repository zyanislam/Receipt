import SplitKit
import SwiftUI

/// Records a payment: the full amount by default, or part of it, with how and when it was paid.
struct PaymentSheet: View {
    let hangout: Hangout
    let transfer: Transfer
    let kind: Payment.Kind

    @Environment(\.dismiss) private var dismiss
    @Environment(AppServices.self) private var services
    @State private var amountText: String
    @State private var method = ""
    @State private var note = ""
    @State private var paidAt = Date.now
    @State private var error: Error?

    init(hangout: Hangout, transfer: Transfer, kind: Payment.Kind) {
        self.hangout = hangout
        self.transfer = transfer
        self.kind = kind
        _amountText = State(initialValue: hangout.formatter.editingString(transfer.amount))
    }

    var body: some View {
        let formatter = hangout.formatter
        let amount = formatter.money(from: amountText)
        let from = hangout.person(transfer.from.rawValue)
        let to = hangout.person(transfer.to.rawValue)

        NavigationStack {
            Form {
                Section {
                    if let from, let to {
                        PersonLabel(person: from, detail: String(localized: "Paying \(to.displayName)"))
                    }
                    TextField("Amount", text: $amountText, prompt: Text(formatter.string(.zero)))
                        .font(Theme.Font.amountLarge)
                        .keyboardType(.decimalPad)
                } footer: {
                    Text(remainingText(amount, formatter))
                        .foregroundStyle(amount?.isPositive == true ? Theme.Color.textSecondary : Theme.Color.negative)
                }

                Section("How") {
                    TextField("Method", text: $method, prompt: Text("Cash, bank transfer…"))
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: Theme.Space.s) {
                            ForEach(services.hangouts.paymentMethods(), id: \.self) { suggestion in
                                Button(suggestion) { method = suggestion }
                                    .buttonStyle(.bordered)
                                    .tint(method == suggestion ? Theme.Color.accent : Theme.Color.textSecondary)
                            }
                        }
                    }
                    DatePicker("Paid on", selection: $paidAt, in: ...Date.now)
                    TextField("Note", text: $note, prompt: Text("Optional"))
                }
            }
            .receiptForm()
            .navigationTitle(kind == .iou ? "Pay back" : "Record payment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save(amount) }
                        .disabled(amount?.isPositive != true)
                }
            }
            .errorAlert($error)
        }
    }

    private func remainingText(_ amount: Money?, _ formatter: MoneyFormatter) -> String {
        guard let amount, amount.isPositive else { return String(localized: "Enter an amount above zero.") }
        let left = transfer.amount - amount
        if left.isZero { return String(localized: "Pays it all.") }
        if left.isPositive { return String(localized: "\(formatter.string(left)) still to pay after this.") }
        return String(localized: "\(formatter.string(-left)) more than owed. It'll show as owed back.")
    }

    private func save(_ amount: Money?) {
        guard let amount else { return }
        do {
            try services.hangouts.record(
                PaymentDraft(from: transfer.from.rawValue, to: transfer.to.rawValue, amount: amount,
                             kind: kind, method: method, note: note, paidAt: paidAt),
                in: hangout
            )
            dismiss()
        } catch {
            self.error = error
        }
    }
}
