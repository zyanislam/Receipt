import SwiftData
import SwiftUI

/// Creates or edits a saved group of friends.
struct GroupEditorView: View {
    let group: FriendGroup?

    @Environment(\.dismiss) private var dismiss
    @Environment(AppServices.self) private var services
    @Query(filter: #Predicate<Person> { !$0.isArchived }, sort: \Person.name)
    private var people: [Person]

    @State private var name: String
    @State private var selected: [UUID]
    @State private var confirmingDelete = false
    @State private var error: Error?
    @State private var once = Once()

    init(group: FriendGroup?) {
        self.group = group
        _name = State(initialValue: group?.name ?? "")
        _selected = State(initialValue: group?.people.map(\.id) ?? [])
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name, prompt: Text("Uni gang, work lunch…"))
                        .accessibilityLabel("Name")
                }
                Section {
                    ForEach(sortedPeople) { person in
                        SelectableRow(isOn: selected.contains(person.id)) {
                            if let index = selected.firstIndex(of: person.id) {
                                selected.remove(at: index)
                            } else {
                                selected.append(person.id)
                            }
                        } label: {
                            PersonLabel(person: person, showsAvatar: true)
                        }
                    }
                } header: {
                    Text("Who's in it")
                } footer: {
                    Text("\(selected.count) selected")
                }
                if group != nil {
                    Section {
                        Button("Delete group", role: .destructive) { confirmingDelete = true }
                    }
                }
            }
            .receiptForm()
            .navigationTitle(group == nil ? "New group" : "Edit group")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || selected.isEmpty)
                }
            }
            .confirmationDialog("Delete \(group?.name ?? "")?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete group", role: .destructive) {
                    guard let group else { return }
                    do {
                        try services.people.deleteGroup(group)
                        dismiss()
                    } catch {
                        self.error = error
                    }
                }
            } message: {
                Text("The people stay; only the group goes.")
            }
            .errorAlert($error)
        }
    }

    private var sortedPeople: [Person] {
        people.filter(\.isMe) + people.filter { !$0.isMe }
    }

    private func save() {
        do {
            try once.run {
                let chosen = selected.compactMap { id in people.first { $0.id == id } }
                try services.people.saveGroup(group, name: name, people: chosen)
                dismiss()
            }
        } catch {
            self.error = error
        }
    }
}
