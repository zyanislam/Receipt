import SwiftData
import SwiftUI

/// Adds people to a hangout that already started.
struct AddPeopleView: View {
    let hangout: Hangout

    @Environment(\.dismiss) private var dismiss
    @Environment(AppServices.self) private var services
    @Query(filter: #Predicate<Person> { !$0.isArchived }, sort: \Person.name)
    private var people: [Person]

    @State private var selected: Set<UUID> = []
    @State private var newName = ""
    @State private var error: Error?
    @State private var once = Once()

    var body: some View {
        NavigationStack {
            Form {
                GroupPicker(excluding: Set(hangout.memberIDs)) { selected.formUnion($0.map(\.id)) }

                Section {
                    ForEach(available) { person in
                        SelectableRow(isOn: selected.contains(person.id)) {
                            if selected.contains(person.id) { selected.remove(person.id) } else { selected.insert(person.id) }
                        } label: {
                            PersonLabel(person: person, showsAvatar: true)
                        }
                    }
                    HStack {
                        TextField("Add someone new", text: $newName)
                            .submitLabel(.done)
                            .onSubmit(addPerson)
                        if hasTypedName {
                            Button("Add", action: addPerson)
                        }
                    }
                } footer: {
                    if !(hangout.expenses ?? []).isEmpty {
                        Text("They won't be added to expenses already in this hangout.")
                    }
                }
            }
            .receiptForm()
            .navigationTitle("Add people")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: save).disabled(selected.isEmpty && !hasTypedName)
                }
            }
            .errorAlert($error)
        }
    }

    private var available: [Person] {
        let members = Set(hangout.memberIDs)
        return people.filter { !members.contains($0.id) }
    }

    /// Typed but not added yet. It still counts when you press Add at the top.
    private var hasTypedName: Bool { !newName.trimmingCharacters(in: .whitespaces).isEmpty }

    private func addPerson() {
        guard hasTypedName else { return }
        do {
            selected.insert(try services.people.add(name: newName).id)
            newName = ""
        } catch {
            self.error = error
        }
    }

    private func save() {
        do {
            try once.run {
                let typed = hasTypedName ? try services.people.add(name: newName) : nil
                try services.hangouts.addMembers(available.filter { selected.contains($0.id) && $0.id != typed?.id } + [typed].compactMap { $0 }, to: hangout)
                dismiss()
            }
        } catch {
            self.error = error
        }
    }
}
