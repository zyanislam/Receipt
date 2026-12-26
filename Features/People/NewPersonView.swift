import SwiftUI

/// A new friend: a photo if you like, a name, and an email if you want to send them receipts.
struct NewPersonView: View {
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var email = ""
    @State private var photo: Data?
    @State private var error: Error?
    @State private var once = Once()
    @FocusState private var nameIsFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PhotoEditor(photo: photo, name: name) { choose($0) }
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
                Section {
                    TextField("Name", text: $name)
                        .textContentType(.name)
                        .focused($nameIsFocused)
                    TextField("Email (optional)", text: $email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } footer: {
                    Text("Photos stay on this iPhone and in your backups. They're never emailed.")
                }
            }
            .receiptForm()
            .navigationTitle("Add a friend")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        do {
                            try once.run {
                                try services.people.add(name: name, email: email, photo: photo)
                                dismiss()
                            }
                        } catch { self.error = error }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("addFriend")
                }
            }
            .onAppear { nameIsFocused = true }
            .errorAlert($error)
        }
    }

    private func choose(_ data: Data?) {
        guard let data else { photo = nil; return }
        if let small = PhotoData.profile(from: data) { photo = small } else { error = ServiceError.notAPhoto }
    }
}
