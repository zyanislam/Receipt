import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(AppServices.self) private var services
    /// Refresh the export when data changes.
    @Query private var hangouts: [Hangout]

    var body: some View {
        @Bindable var settings = services.settings
        NavigationStack {
            Form {
                Section {
                    NavigationLink {
                        CurrencyPickerView(selection: $settings.currencyCode)
                    } label: {
                        LabeledContent("Currency", value: settings.currencyCode)
                    }
                    Picker("Rounding", selection: $settings.rounding) {
                        ForEach(RoundingChoice.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    Picker("Settle up", selection: $settings.settleUpStyle) {
                        ForEach(SettleUpStyle.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                } header: {
                    Text("New hangouts")
                } footer: {
                    Text("\(settings.settleUpStyle.explanation) With rounding on, everyone except whoever paid gets a round number, and the payer takes the difference. Each hangout can change these.")
                }

                Section {
                    TextField("How to pay you", text: $settings.paymentInstructions,
                              prompt: Text("Pay me by bank transfer or cash. Thanks!"), axis: .vertical)
                        .lineLimit(2...5)
                } header: {
                    Text("Payment instructions")
                } footer: {
                    Text("Added to the end of summaries you share. Shared summaries use your name from the People tab.")
                }

                Section {
                    if let json = try? services.export.json() {
                        ShareLink(
                            item: ExportFile(name: "Kitty backup.json", data: json, type: .json),
                            preview: SharePreview("Kitty backup")
                        ) {
                            Label("Export everything (JSON)", systemImage: "square.and.arrow.up")
                        }
                    }
                    if let csv = try? services.export.csv() {
                        ShareLink(
                            item: ExportFile(name: "Kitty balances.csv", data: Data(csv.utf8), type: .commaSeparatedText),
                            preview: SharePreview("Kitty balances")
                        ) {
                            Label("Export balances (CSV)", systemImage: "tablecells")
                        }
                    }
                } header: {
                    Text("Your data")
                } footer: {
                    Text("Everything is stored on this iPhone. JSON is a full copy; CSV has each person's share and balance per hangout, for spreadsheets.")
                }

                Section("About") {
                    LabeledContent("Version", value: Bundle.main.appVersion)
                }
            }
            .navigationTitle("Settings")
        }
    }
}

private extension Bundle {
    var appVersion: String {
        let version = infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}

#Preview {
    let (services, container) = AppServices.preview()
    SettingsView()
        .environment(services)
        .modelContainer(container)
}
