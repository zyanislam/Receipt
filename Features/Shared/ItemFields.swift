import SwiftUI

/// The name and price of one item.
struct ItemFields: View {
    @Binding var title: String
    @Binding var amountText: String
    let formatter: MoneyFormatter
    /// For a row that was just added.
    var startsTyping = false

    @FocusState private var nameFocused: Bool

    var body: some View {
        HStack {
            TextField("Item", text: $title)
                .font(Theme.Font.headline)
                .accessibilityLabel("Item")
                .focused($nameFocused)
            TextField("Price", text: $amountText, prompt: Text(formatter.string(.zero)))
                .font(Theme.Font.amount)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: Theme.Size.priceField)
                .accessibilityLabel("Price")
        }
        .onAppear { if startsTyping { nameFocused = true } }
    }
}
