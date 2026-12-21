import SwiftUI

/// A searchable list of currencies.
struct CurrencyPickerView: View {
    @Binding var selection: String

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
        let ordered = [selection] + [local].compactMap { $0 }.filter { $0 != selection } + sorted.filter { $0 != selection && $0 != local }
        guard !query.isEmpty else { return ordered }
        return ordered.filter { CurrencyName.label($0).localizedCaseInsensitiveContains(query) }
    }
}
