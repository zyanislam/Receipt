import SwiftUI

/// What a bill in another currency came to. The rate and the amount follow each other.
struct BillCostFields: View {
    let cost: BillCost
    let typeRate: (String) -> Void
    let typeCost: (String) -> Void

    var body: some View {
        Section {
            LabeledContent("1 \(cost.currencyCode) in \(cost.homeCode)") {
                TextField("Rate", text: Binding(get: { cost.rateText }, set: { typeRate($0) }), prompt: Text("0"))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .accessibilityLabel("What 1 \(cost.currencyCode) is worth in \(cost.homeCode)")
                    .accessibilityIdentifier("rate")
            }
            LabeledContent("What it cost in \(cost.homeCode)") {
                TextField("Cost", text: Binding(get: { cost.costText }, set: { typeCost($0) }), prompt: Text(cost.home.string(.zero)))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .accessibilityLabel("What it cost in \(cost.homeCode)")
                    .accessibilityIdentifier("cost")
            }
        } header: {
            Text("This bill is in \(cost.currencyCode)")
        } footer: {
            Text("Type either one. What your bank charged is the most exact.")
        }
    }
}

/// The currency next to an amount. Tap to pick another one.
struct CurrencyChip: View {
    let code: String
    let likely: [String]
    let onPick: (String) -> Void

    @State private var picking = false

    var body: some View {
        Button { picking = true } label: {
            HStack(spacing: Theme.Space.xs) {
                Text(code)
                Image(systemName: "chevron.down").font(Theme.Font.caption)
            }
        }
        .buttonStyle(.receiptChip())
        .accessibilityLabel("Currency of the bill, \(code)")
        .accessibilityIdentifier("billCurrency")
        .sheet(isPresented: $picking) {
            NavigationStack {
                CurrencyPickerView(selection: Binding(get: { code }, set: { onPick($0) }), likely: likely)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { picking = false } } }
            }
        }
    }
}
