import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(AppServices.self) private var services
    /// Refresh the export when data changes.
    @Query private var hangouts: [Hangout]

    @Query(filter: #Predicate<Person> { $0.isMe }) private var me: [Person]

    @State private var renamingMe = false
    @State private var name = ""
    @State private var importing = false
    @State private var pendingImport: ExportArchive?
    @State private var importResult: String?
    @State private var error: Error?

    var body: some View {
        @Bindable var settings = services.settings
        NavigationStack {
            Form {
                Section {
                    Picker("Appearance", selection: $settings.appearance) {
                        ForEach(Appearance.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .sensoryFeedback(.selection, trigger: settings.appearance)
                } header: {
                    Text("Appearance")
                } footer: {
                    Text("System follows your iPhone's light or dark setting.")
                }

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
                    if let me = me.first {
                        PhotoEditor(photo: me.photo, name: me.name) { data in
                            do { try services.people.setPhoto(data, of: me) } catch { self.error = error }
                        }
                        .frame(maxWidth: .infinity)
                        Button {
                            name = me.name
                            renamingMe = true
                        } label: {
                            LabeledContent("Your name", value: me.name)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Changes your name on receipts")
                    }
                    TextField("How to pay you", text: $settings.paymentInstructions,
                              prompt: Text("Pay me by bank transfer or cash. Thanks!"), axis: .vertical)
                        .lineLimit(2...5)
                } header: {
                    Text("You")
                } footer: {
                    Text("Your name and how to pay you go on everything you share. Your photo only shows in this app.")
                }

                Section {
                    Toggle("Require \(AppLock.method)", isOn: Binding(get: { services.lock.isOn }, set: { on in
                        Task { do { try await services.lock.set(on) } catch { self.error = error } }
                    }))
                    if services.lock.isOn {
                        Picker("Lock", selection: Binding(get: { services.lock.delay }, set: { services.lock.delay = $0 })) {
                            ForEach(AppLock.Delay.allCases, id: \.self) { Text($0.label).tag($0) }
                        }
                    }
                } header: {
                    Text("Privacy")
                } footer: {
                    Text("Also hides Receipt in the app switcher and your balance on the widget. Your iPhone's passcode works too.")
                }

                Section {
                    NavigationLink {
                        EmailSettingsView()
                    } label: {
                        LabeledContent("Email", value: services.mail.isConnected ? String(localized: "On") : String(localized: "Off"))
                    }
                } footer: {
                    Text("Send friends what they owe, by link or email, and let them confirm payments.")
                }

                Section {
                    NavigationLink {
                        BackupSettingsView()
                    } label: {
                        LabeledContent {
                            Text(!services.backups.isOn ? "Off" : services.backups.problem == nil ? "On" : "Not working")
                                .foregroundStyle(services.backups.problem == nil ? Theme.Color.textSecondary : Theme.Color.negative)
                        } label: {
                            Label("Automatic backups", systemImage: "externaldrive.badge.icloud")
                        }
                    }
                    NavigationLink {
                        ReceiptsView(hangout: nil)
                    } label: {
                        Label("Scanned receipts", systemImage: "doc.text.image")
                    }
                    ShareLink(
                        item: ExportFile(name: "Receipt backup.json", type: .json) { try services.export.json() },
                        preview: SharePreview("Receipt backup")
                    ) {
                        Label("Export everything (JSON)", systemImage: "square.and.arrow.up")
                    }
                    ShareLink(
                        item: ExportFile(name: "Receipt balances.csv", type: .commaSeparatedText) { Data(try services.export.csv().utf8) },
                        preview: SharePreview("Receipt balances")
                    ) {
                        Label("Export balances (CSV)", systemImage: "tablecells")
                    }
                    Button("Import a backup (JSON)", systemImage: "square.and.arrow.down") { importing = true }
                } header: {
                    Text("Your data")
                } footer: {
                    Text("Your hangouts are stored on this iPhone. Only payments you ask about go online. JSON is a full copy you can import again; CSV has each person's share and balance per hangout, for spreadsheets.")
                }

                Section {
                    let hasSample = hangouts.contains { $0.id == SampleData.hangoutID }
                    Button(hasSample ? "Start the sample again" : "Add a sample hangout", systemImage: "sparkles") {
                        do {
                            try services.sample.add()
                            services.router.showHangouts()
                        } catch { self.error = error }
                    }
                    if hasSample {
                        Button("Remove the sample", systemImage: "trash", role: .destructive) {
                            do { try services.sample.remove() } catch { self.error = error }
                        }
                        .foregroundStyle(Theme.Color.negative)
                    }
                } header: {
                    Text("Try it out")
                } footer: {
                    Text("Made-up friends and a payment to confirm. It counts in your totals until you remove it. Nobody is emailed.")
                }

                Section("About") {
                    LabeledContent("Version", value: Bundle.main.appVersion)
                }
            }
            .receiptForm()
            .navigationTitle("Settings")
            .toolbar {
                KittyMarkToolbarItem()
                if services.mail.isConnected { ActivityToolbarItem(services: services) }
            }
            .alert("Your name", isPresented: $renamingMe) {
                TextField("Name", text: $name)
                Button("Cancel", role: .cancel) {}
                Button("Save") {
                    guard let me = me.first else { return }
                    do { try services.people.rename(me, to: name) } catch { self.error = error }
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                do {
                    let url = try result.get()
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    pendingImport = try services.importer.read(Data(contentsOf: url))
                } catch {
                    self.error = error
                }
            }
            .confirmationDialog(
                importQuestion,
                isPresented: Binding(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } }),
                titleVisibility: .visible,
                presenting: pendingImport
            ) { archive in
                Button("Add to what's here") { restore(archive, mode: .merge) }
                Button("Replace everything", role: .destructive) { restore(archive, mode: .replace) }
            } message: { _ in
                Text("Adding keeps everything here and skips hangouts you already have. Replacing deletes everything on this iPhone first, and can't be undone.")
            }
            .alert("Backup imported", isPresented: Binding(get: { importResult != nil }, set: { if !$0 { importResult = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(importResult ?? "")
            }
            .errorAlert($error)
        }
    }
}

extension SettingsView {
    private var importQuestion: String {
        guard let archive = pendingImport else { return "" }
        return String(localized: "This backup has \(archive.people.count) people and \(archive.hangouts.count) hangouts.")
    }

    private func restore(_ archive: ExportArchive, mode: ImportService.Mode) {
        do {
            let summary = try services.importer.restore(archive, mode: mode)
            var parts = [String(localized: "Added \(summary.hangoutsAdded) hangouts and \(summary.peopleAdded) people.")]
            if summary.hangoutsSkipped > 0 {
                parts.append(String(localized: "Skipped \(summary.hangoutsSkipped) you already had."))
            }
            importResult = parts.joined(separator: " ")
        } catch {
            self.error = error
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
