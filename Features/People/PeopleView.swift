import SwiftData
import SwiftUI

struct PeopleView: View {
    @Environment(AppServices.self) private var services
    @Query(sort: \Person.name) private var people: [Person]
    @Query(sort: \FriendGroup.name) private var groups: [FriendGroup]
    /// Recalculate balances when any hangout changes.
    @Query private var hangouts: [Hangout]

    @State private var addingPerson = false
    @State private var renamingMe = false
    @State private var name = ""
    @State private var editingGroup: GroupTarget?
    @State private var error: Error?

    enum GroupTarget: Identifiable {
        case new
        case edit(FriendGroup)

        var id: String {
            switch self {
            case .new: "new"
            case .edit(let group): group.id.uuidString
            }
        }
    }

    var body: some View {
        let ledger = services.ledger.ledger()
        NavigationStack {
            List {
                if !ledger.owedToMe.isZero || !ledger.iOwe.isZero {
                    Section {
                        if !ledger.owedToMe.isZero {
                            LabeledContent("You're owed") {
                                Text(ledger.owedToMe.formatted()).font(Theme.Font.amount).foregroundStyle(Theme.Color.positive)
                            }
                        }
                        if !ledger.iOwe.isZero {
                            LabeledContent("You owe") {
                                Text(ledger.iOwe.formatted()).font(Theme.Font.amount).foregroundStyle(Theme.Color.negative)
                            }
                        }
                    }
                }

                if let me = people.first(where: \.isMe) {
                    Section {
                        Button {
                            name = me.name
                            renamingMe = true
                        } label: {
                            PersonLabel(person: me, detail: me.name, showsAvatar: true)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Section("Friends") {
                    if friends.isEmpty {
                        Text("Add the people you hang out with.")
                            .foregroundStyle(Theme.Color.textSecondary)
                    }
                    ForEach(friends) { person in
                        NavigationLink {
                            PersonDetailView(person: person)
                        } label: {
                            PersonLabel(person: person, detail: BalanceText.withMe(ledger.person(person.id).withMe), showsAvatar: true)
                        }
                        .swipeActions {
                            Button("Archive", systemImage: "archivebox") {
                                do { try services.people.archive(person) } catch { self.error = error }
                            }
                        }
                    }
                }

                Section {
                    ForEach(groups) { group in
                        Button { editingGroup = .edit(group) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(group.name).foregroundStyle(Theme.Color.textPrimary)
                                Text(group.people.map(\.displayName).formatted(.list(type: .and)))
                                    .font(Theme.Font.caption)
                                    .foregroundStyle(Theme.Color.textSecondary)
                                    .lineLimit(1)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    Button("New group", systemImage: "person.3") { editingGroup = .new }
                } header: {
                    Text("Groups")
                } footer: {
                    Text("Add a whole group to a hangout in one tap.")
                }

                if !archived.isEmpty {
                    Section {
                        ForEach(archived) { person in
                            NavigationLink {
                                PersonDetailView(person: person)
                            } label: {
                                PersonLabel(person: person, showsAvatar: true)
                            }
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
            .receiptList()
            .navigationTitle("People")
            .toolbar {
                KittyMarkToolbarItem()
                ToolbarItem(placement: .primaryAction) {
                    Button("Add person", systemImage: "plus") {
                        name = ""
                        addingPerson = true
                    }
                }
            }
            .alert("Add person", isPresented: $addingPerson) {
                TextField("Name", text: $name)
                Button("Cancel", role: .cancel) {}
                Button("Add") {
                    do { try services.people.add(name: name) } catch { self.error = error }
                }
            }
            .alert("Your name", isPresented: $renamingMe) {
                TextField("Name", text: $name)
                Button("Cancel", role: .cancel) {}
                Button("Save") {
                    guard let me = people.first(where: \.isMe) else { return }
                    do { try services.people.rename(me, to: name) } catch { self.error = error }
                }
            }
            .sheet(item: $editingGroup) { target in
                switch target {
                case .new: GroupEditorView(group: nil)
                case .edit(let group): GroupEditorView(group: group)
                }
            }
            .errorAlert($error)
        }
    }

    private var friends: [Person] { people.filter { !$0.isMe && !$0.isArchived } }
    private var archived: [Person] { people.filter { !$0.isMe && $0.isArchived } }
}

#Preview {
    let (services, container) = AppServices.preview { people, hangouts in
        let me = try people.ensureMe()
        let ana = try people.add(name: "Ana")
        let rafi = try people.add(name: "Rafi")
        let hangout = try hangouts.create(title: "Dinner", date: .now, people: [me, ana, rafi])
        try hangouts.save(ExpenseDraft(id: UUID(), title: "Dinner", total: .init(minor: 90_000), payerID: me.id,
                                       participantIDs: Set(hangout.memberIDs)), in: hangout)
        try people.saveGroup(nil, name: "Uni gang", people: [ana, rafi])
    }
    PeopleView()
        .environment(services)
        .modelContainer(container)
}
