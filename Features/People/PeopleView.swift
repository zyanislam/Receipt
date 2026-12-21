import SwiftData
import SwiftUI

struct PeopleView: View {
    @Environment(AppServices.self) private var services
    @Query(sort: \Person.name) private var people: [Person]

    @State private var editor: NameEditor?
    @State private var name = ""
    @State private var error: Error?

    /// Adding someone new, or renaming someone.
    enum NameEditor: Identifiable {
        case add
        case rename(Person)

        var id: String {
            switch self {
            case .add: "add"
            case .rename(let person): person.id.uuidString
            }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if let me = people.first(where: \.isMe) {
                    Section {
                        Button { startEditing(.rename(me)) } label: { PersonLabel(person: me, detail: me.name) }
                            .buttonStyle(.plain)
                    }
                }

                Section("Friends") {
                    if friends.isEmpty {
                        Text("Add the people you hang out with.")
                            .foregroundStyle(Theme.Color.textSecondary)
                    }
                    ForEach(friends) { person in
                        Button { startEditing(.rename(person)) } label: { PersonLabel(person: person) }
                            .buttonStyle(.plain)
                            .swipeActions {
                                Button("Archive", systemImage: "archivebox") {
                                    do { try services.people.archive(person) } catch { self.error = error }
                                }
                            }
                    }
                }

                if !archived.isEmpty {
                    Section {
                        ForEach(archived) { person in
                            PersonLabel(person: person)
                                .swipeActions {
                                    Button("Restore", systemImage: "arrow.uturn.backward") {
                                        do { try services.people.restore(person) } catch { self.error = error }
                                    }
                                    .tint(Theme.Color.accent)
                                }
                        }
                    } header: {
                        Text("Archived")
                    } footer: {
                        Text("Archived people stay in past hangouts but aren't offered for new ones.")
                    }
                }
            }
            .navigationTitle("People")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Add person", systemImage: "plus") { startEditing(.add) }
                }
            }
            .alert(editorTitle, isPresented: Binding(get: { editor != nil }, set: { if !$0 { editor = nil } })) {
                TextField("Name", text: $name)
                Button("Cancel", role: .cancel) {}
                Button("Save", action: saveName)
            }
            .errorAlert($error)
        }
    }

    private var friends: [Person] { people.filter { !$0.isMe && !$0.isArchived } }
    private var archived: [Person] { people.filter { !$0.isMe && $0.isArchived } }

    private var editorTitle: String {
        switch editor {
        case .rename(let person) where person.isMe: String(localized: "Your name")
        case .rename: String(localized: "Rename")
        default: String(localized: "Add person")
        }
    }

    private func startEditing(_ mode: NameEditor) {
        if case .rename(let person) = mode { name = person.name } else { name = "" }
        editor = mode
    }

    private func saveName() {
        do {
            switch editor {
            case .rename(let person): try services.people.rename(person, to: name)
            case .add, nil: try services.people.add(name: name)
            }
        } catch {
            self.error = error
        }
    }
}

#Preview {
    let (services, container) = AppServices.preview { people, _ in
        _ = try people.add(name: "Ana")
        _ = try people.add(name: "Rafi")
    }
    PeopleView()
        .environment(services)
        .modelContainer(container)
}
