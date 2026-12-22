import SwiftData
import SwiftUI

struct NewHangoutView: View {
    var onCreate: (Hangout) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(AppServices.self) private var services
    @Query(filter: #Predicate<Person> { !$0.isArchived }, sort: \Person.name)
    private var people: [Person]

    @State private var title = ""
    @State private var date = Date.now
    @State private var selected: Set<UUID> = []
    @State private var newName = ""
    @State private var error: Error?
    @FocusState private var addingPerson: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $title, prompt: Text(services.hangouts.defaultTitle(for: date)))
                        .accessibilityLabel("Title")
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                }

                GroupPicker { selected.formUnion($0.map(\.id)) }

                Section {
                    ForEach(sortedPeople) { person in
                        SelectableRow(isOn: selected.contains(person.id)) {
                            toggle(person)
                        } label: {
                            PersonLabel(person: person, showsAvatar: true)
                        }
                    }
                    HStack {
                        TextField("Add someone new", text: $newName)
                            .focused($addingPerson)
                            .submitLabel(.done)
                            .onSubmit(addPerson)
                        if !newName.trimmingCharacters(in: .whitespaces).isEmpty {
                            Button("Add", action: addPerson)
                        }
                    }
                } header: {
                    Text("Who's coming")
                }
            }
            .receiptForm()
            .navigationTitle("New hangout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                ReceiptActionBar(background: Theme.Color.surface) {
                    Button(selected.count < 2
                           ? String(localized: "Pick at least one friend")
                           : String(localized: "Create for \(selected.count) people"), action: create)
                        .buttonStyle(.receipt)
                        .disabled(selected.count < 2)
                        .accessibilityIdentifier("create")
                }
            }
            .onAppear {
                if selected.isEmpty, let me = people.first(where: \.isMe) { selected.insert(me.id) }
                // Nobody to pick yet: go straight to typing a name.
                if people.allSatisfy(\.isMe) { addingPerson = true }
            }
            .errorAlert($error)
        }
    }

    private var sortedPeople: [Person] {
        people.filter(\.isMe) + people.filter { !$0.isMe }
    }

    private func toggle(_ person: Person) {
        if selected.contains(person.id) { selected.remove(person.id) } else { selected.insert(person.id) }
    }

    private func addPerson() {
        guard !newName.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        do {
            let person = try services.people.add(name: newName)
            selected.insert(person.id)
            newName = ""
            addingPerson = true
        } catch {
            self.error = error
        }
    }

    private func create() {
        do {
            let chosen = sortedPeople.filter { selected.contains($0.id) }
            let hangout = try services.hangouts.create(title: title, date: date, people: chosen)
            dismiss()
            onCreate(hangout)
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
    NewHangoutView { _ in }
        .environment(services)
        .modelContainer(container)
}
