import SwiftUI

/// The name and price of one receipt item, for fixing what was read.
struct ItemFields: View {
    @Binding var title: String
    @Binding var amountText: String
    let formatter: MoneyFormatter

    var body: some View {
        HStack {
            TextField("Item", text: $title)
                .font(Theme.Font.headline)
                .accessibilityLabel("Item")
            TextField("Price", text: $amountText, prompt: Text(formatter.string(.zero)))
                .font(Theme.Font.amount)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: Theme.Size.priceField)
                .accessibilityLabel("Price")
        }
    }
}
