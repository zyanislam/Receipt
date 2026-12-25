import SwiftData
import SwiftUI

/// Connects the app to your own email service, and says what it keeps online.
struct EmailSettingsView: View {
    @Environment(AppServices.self) private var services
    @Query(filter: #Predicate<Person> { $0.isMe }) private var me: [Person]

    @State private var code = ""
    @State private var myEmail = ""
    @State private var working = false
    @State private var confirmingDelete = false
    @State private var error: Error?

    var body: some View {
        let mail = services.mail
        Form {
            if let connection = mail.connection {
                Section {
                    LabeledContent("Service", value: connection.url.host() ?? "")
                    LabeledContent("Status", value: mail.problem == nil ? String(localized: "Connected") : String(localized: "Not working"))
                    if let problem = mail.problem {
                        Text(problem.localizedDescription)
                            .foregroundStyle(Theme.Color.negative)
                    }
                    NotificationsRow()
                    Button("Check now", systemImage: "arrow.clockwise") { run { await mail.refresh() } }
                } footer: {
                    Text("Tap Ask in Settle up, then send a link yourself or email it. They tap a button to say they've paid, and whoever gets the money confirms. Answers pop up while the app is open. While it's closed, iOS decides when it may check, so they can come later.")
                }

                Section {
                    TextField("Your email", text: $myEmail, prompt: Text("you@example.com"))
                        .keyboardType(.emailAddress)
                        .textContentType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onSubmit(saveMyEmail)
                    if myEmail != (me.first?.email ?? "") {
                        Button("Save", action: saveMyEmail)
                    }
                } header: {
                    Text("Your email")
                } footer: {
                    Text("For the quickest news: you get an email as soon as someone says they've paid you, and friends' replies come to you, so they'll see this address.")
                }

                Section {
                    Button("Disconnect") { run { try mail.disconnect() } }
                    Button("Delete everything online", role: .destructive) { confirmingDelete = true }
                        .foregroundStyle(Theme.Color.negative)
                        .confirmationDialog("Delete everything online?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                            Button("Delete", role: .destructive) { run { try await mail.deleteEverythingOnline() } }
                        } message: {
                            Text("Links already emailed stop working. Nothing on this iPhone is deleted. Anyone who stopped emails stays on the stop list.")
                        }
                }
            } else {
                Section {
                    SecureField("Connection code", text: $code)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button(working ? "Connecting…" : "Connect", action: connect)
                        .disabled(code.isEmpty)
                } header: {
                    Text("Connect your email service")
                } footer: {
                    Text("Run the setup script on your Mac once. It copies a code to paste here.")
                }
            }

            Section {
                Group {
                    Text("When you ask someone, your service keeps both names, the amount, the hangout's title, how to pay you, and email addresses it may write to. Someone you only send a link to isn't emailed, and their address stays here. Anyone with the link can open that page. It deletes them 30 days after the payment is finished, or 90 days after the last answer.")
                    Text("When you let friends pick, it keeps the bill's title, its items and prices, and the names of everyone on it. No photo, total or email addresses. They're deleted as soon as you use the picks, or after 30 days.")
                }
                .font(Theme.Font.subheadline)
                .foregroundStyle(Theme.Color.textSecondary)
            } header: {
                Text("What goes online")
            }
        }
        .receiptForm()
        .disabled(working)
        .navigationTitle("Email")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { myEmail = me.first?.email ?? "" }
        .errorAlert($error)
    }

    private func connect() {
        run {
            try await services.mail.connect(code: code)
            code = ""
        }
    }

    private func saveMyEmail() {
        guard let me = me.first else { return }
        do {
            try services.people.setEmail(myEmail, of: me)
            myEmail = me.email ?? ""
        } catch { self.error = error }
    }

    private func run(_ action: @escaping () async throws -> Void) {
        Task {
            working = true
            defer { working = false }
            do { try await action() } catch { self.error = error }
        }
    }
}
