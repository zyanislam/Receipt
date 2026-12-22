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
                    BalanceLines(owedToMe: ledger.owedToMe, iOwe: ledger.iOwe)
                        .receiptRow()
                }

                if let me = people.first(where: \.isMe) {
                    Section {
                        Button {
                            name = me.name
                            renamingMe = true
                        } label: {
                            HStack {
                                PersonLabel(person: me, detail: String(localized: "Name on receipts: \(me.name)"), showsAvatar: true)
                                Spacer()
                                Image(systemName: "pencil").foregroundStyle(Theme.Color.textSecondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Changes your name on receipts")
                        .receiptRow()
                    }
                }

                Section {
                    if friends.isEmpty {
                        VStack(alignment: .leading, spacing: Theme.Space.s) {
                            Text("Add the people you hang out with.")
                                .foregroundStyle(Theme.Color.textSecondary)
                            Button("Add a friend", systemImage: "plus") {
                                name = ""
                                addingPerson = true
                            }
                            .buttonStyle(.receiptChip(isOn: true))
                        }
                        .receiptRow(rule: false)
                    }
                    ForEach(friends) { person in
                        let balance = ledger.person(person.id).withMe
                        NavigationLink {
                            PersonDetailView(person: person)
                        } label: {
                            PersonLabel(person: person, detail: BalanceText.withMe(balance), showsAvatar: true,
                                        detailColor: PersonDetailView.tone(balance))
                        }
                        .receiptRow()
                        .swipeActions {
                            Button("Archive", systemImage: "archivebox") {
                                do { try services.people.archive(person) } catch { self.error = error }
                            }
                        }
                    }
                } header: {
                    Text("Friends").receiptHeader()
                }

                Section {
                    ForEach(groups) { group in
                        Button { editingGroup = .edit(group) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(group.name).font(Theme.Font.headline).foregroundStyle(Theme.Color.textPrimary)
                                Text(group.people.map(\.displayName).formatted(.list(type: .and)))
                                    .font(Theme.Font.caption)
                                    .foregroundStyle(Theme.Color.textSecondary)
                                    .lineLimit(1)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .receiptRow()
                    }
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        Button("New group", systemImage: "person.3") { editingGroup = .new }
                            .buttonStyle(.receiptChip())
                        Text("Add a whole group to a hangout in one tap.").receiptFooter()
                    }
                    .receiptRow(rule: false)
                } header: {
                    Text("Groups").receiptHeader()
                }

                if !archived.isEmpty {
                    Section {
                        ForEach(archived) { person in
                            NavigationLink {
                                PersonDetailView(person: person)
                            } label: {
                                PersonLabel(person: person, showsAvatar: true)
                            }
                            .receiptRow()
                            .swipeActions {
                                Button("Restore", systemImage: "arrow.uturn.backward") {
                                    do { try services.people.restore(person) } catch { self.error = error }
                                }
                                .tint(Theme.Color.accent)
                            }
                        }
                        Text("Archived people stay in past hangouts but aren't offered for new ones.")
                            .receiptFooter()
                            .receiptRow(rule: false)
                    } header: {
                        Text("Archived").receiptHeader()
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
