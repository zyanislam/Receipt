import SwiftUI

/// A searchable list of currencies.
struct CurrencyPickerView: View {
    @Binding var selection: String
    /// Shown first, in this order.
    var likely: [String] = []

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        List {
            ForEach(codes, id: \.self) { code in
                SelectableRow(isOn: code == selection) {
                    selection = code
                    dismiss()
                } label: {
                    Text(CurrencyName.label(code))
                }
            }
        }
        .receiptList()
        .navigationTitle("Currency")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Name or code")
    }

    private var codes: [String] {
        let all = Set(Locale.commonISOCurrencyCodes).union([selection])
        let sorted = all.sorted { CurrencyName.label($0) < CurrencyName.label($1) }
        let local = Locale.current.currency?.identifier
        let first = ([selection] + likely + [local].compactMap { $0 }).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        let ordered = first + sorted.filter { !first.contains($0) }
        guard !query.isEmpty else { return ordered }
        return ordered.filter { CurrencyName.label($0).localizedCaseInsensitiveContains(query) }
    }
}
