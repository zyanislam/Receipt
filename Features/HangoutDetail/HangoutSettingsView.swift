import SwiftUI

/// Title, date, note, currency, rounding and settle-up style for one hangout.
struct HangoutSettingsView: View {
    let hangout: Hangout

    @Environment(\.dismiss) private var dismiss
    @Environment(AppServices.self) private var services
    @State private var title: String
    @State private var date: Date
    @State private var note: String
    @State private var currencyCode: String
    @State private var rounding: RoundingChoice
    @State private var style: SettleUpStyle
    @State private var error: Error?

    init(hangout: Hangout) {
        self.hangout = hangout
        _title = State(initialValue: hangout.title)
        _date = State(initialValue: hangout.date)
        _note = State(initialValue: hangout.note ?? "")
        _currencyCode = State(initialValue: hangout.currencyCode)
        let exponent = hangout.formatter.exponent
        _rounding = State(initialValue: RoundingChoice(unitMinor: hangout.roundingUnitMinor, exponent: exponent) ?? .exact)
        _style = State(initialValue: SettleUpStyle(rawValue: hangout.settlementStyle) ?? .simplified)
    }

    var body: some View {
        let canChangeCurrency = services.hangouts.canChangeCurrency(of: hangout)
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $title)
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    TextField("Note", text: $note, prompt: Text("Optional"), axis: .vertical)
                        .accessibilityLabel("Note")
                }

                Section {
                    if canChangeCurrency {
                        NavigationLink {
                            CurrencyPickerView(selection: $currencyCode)
                        } label: {
                            LabeledContent("Currency", value: currencyCode)
                        }
                    } else {
                        LabeledContent("Currency", value: currencyCode)
                    }
                    Picker("Rounding", selection: $rounding) {
                        ForEach(RoundingChoice.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    Picker("Settle up", selection: $style) {
                        ForEach(SettleUpStyle.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                } header: {
                    Text("Money")
                } footer: {
                    Text(canChangeCurrency
                         ? style.explanation
                         : String(localized: "\(style.explanation) The currency can't change once expenses or payments are in."))
                }
            }
            .receiptForm()
            .navigationTitle("Hangout settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .errorAlert($error)
        }
    }

    private func save() {
        do {
            try services.hangouts.update(hangout, title: title, date: date, note: note,
                                         currencyCode: currencyCode, rounding: rounding, style: style)
            dismiss()
        } catch {
            self.error = error
        }
    }
}
