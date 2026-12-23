import SwiftUI

/// Chooses where backups go, and says plainly whether they're working.
struct BackupSettingsView: View {
    @Environment(AppServices.self) private var services
    @State private var choosing = false
    @State private var error: Error?

    var body: some View {
        let backups = services.backups
        Form {
            if let folder = backups.folderName {
                Section {
                    LabeledContent("Folder", value: folder)
                    LabeledContent("Last backup") {
                        if let date = backups.lastBackup {
                            Text(date, format: .relative(presentation: .named))
                        } else {
                            Text("Not yet")
                        }
                    }
                    if let problem = backups.problem {
                        Text(problem).foregroundStyle(Theme.Color.negative)
                    }
                    Button(backups.isWorking ? "Backing up…" : "Back up now", systemImage: "arrow.clockwise") { run { try await backups.backUp() } }
                    Button("Choose another folder", systemImage: "folder") { choosing = true }
                } footer: {
                    Text("Backs up when you leave the app, if anything changed. The last \(BackupService.keeps) days are kept.")
                }
                Section {
                    Button("Turn off") { backups.turnOff() }
                } footer: {
                    Text("Backups already in the folder stay there.")
                }
            } else {
                Section {
                    Button("Choose a folder", systemImage: "folder.badge.plus") { choosing = true }
                } footer: {
                    Text("Pick one in iCloud Drive, so your backups survive if you lose this iPhone.")
                }
            }

            Section("Getting it back") {
                Text("On a new iPhone, or after deleting the app: go to Settings, tap Import a backup, and choose the newest file. Then choose the folder here again.")
                    .font(Theme.Font.subheadline)
                    .foregroundStyle(Theme.Color.textSecondary)
            }
            Section("What's in it") {
                Text("Everything: hangouts, people, emails, photos and receipts. The files aren't locked, so choose a folder only you can open.")
                    .font(Theme.Font.subheadline)
                    .foregroundStyle(Theme.Color.textSecondary)
            }
        }
        .receiptForm()
        .disabled(backups.isWorking)
        .navigationTitle("Automatic backups")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { result in
            run { try await backups.turnOn(folder: result.get()) }
        }
        .errorAlert($error)
    }

    private func run(_ action: @escaping () async throws -> Void) {
        Task { do { try await action() } catch { self.error = error } }
    }
}

/// On the home page only when backups have stopped working, since nobody checks Settings for that.
struct BackupWarning: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        if services.backups.needsAttention() {
            NavigationLink {
                BackupSettingsView()
            } label: {
                Label("Backups have stopped working. Tap to fix.", systemImage: "exclamationmark.icloud")
                    .font(Theme.Font.callout)
                    .foregroundStyle(Theme.Color.negative)
            }
            .receiptRow(rule: false)
        }
    }
}
