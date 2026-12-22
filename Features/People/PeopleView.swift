import SwiftData
import SwiftUI

struct PeopleView: View {
    @Environment(AppServices.self) private var services
    @Query(sort: \Person.name) private var people: [Person]
    @Query(sort: \FriendGroup.name) private var groups: [FriendGroup]
    /// Recalculate balances when any hangout changes.
    @Query private var hangouts: [Hangout]

    @State private var addingPerson = false
    @State private var showsArchived = false
    @State private var name = ""
    @State private var email = ""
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
        let sections = PeopleSections(friends: friends) { ledger.person($0.id).withMe }
        NavigationStack {
            List {
                if friends.isEmpty {
                    ContentUnavailableView {
                        Label("No friends yet", systemImage: "person.2")
                    } actions: {
                        Button("Add a friend", systemImage: "plus", action: addPerson)
                            .buttonStyle(.receiptChip(isOn: true))
                    }
                    .receiptRow(rule: false)
                }

                if !sections.owesYou.isEmpty {
                    Section {
                        ForEach(sections.owesYou) { row in
                            personRow(row.person, amount: row.amount, color: Theme.Color.positive,
                                      spoken: String(localized: "owes you \(row.amount.formatted())"))
                        }
                    } header: {
                        Text("Owes you").receiptHeader()
                    }
                }
                if !sections.youOwe.isEmpty {
                    Section {
                        ForEach(sections.youOwe) { row in
                            personRow(row.person, amount: row.amount, color: Theme.Color.negative,
                                      spoken: String(localized: "you owe \(row.amount.formatted())"))
                        }
                    } header: {
                        Text("You owe").receiptHeader()
                    }
                }
                if !sections.square.isEmpty {
                    Section {
                        ForEach(sections.square) { personRow($0) }
                    } header: {
                        Text("All square").receiptHeader()
                    }
                }

                if !groups.isEmpty {
                    Section {
                        ForEach(groups) { group in
                            Button { editingGroup = .edit(group) } label: {
                                HStack {
                                    Text(group.name)
                                        .font(Theme.Font.headline)
                                        .foregroundStyle(Theme.Color.textPrimary)
                                    Spacer()
                                    Label("\(group.people.count)", systemImage: "person.2")
                                        .font(Theme.Font.subheadline)
                                        .foregroundStyle(Theme.Color.textSecondary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(group.name), \(group.people.count) people")
                            .receiptRow()
                        }
                    } header: {
                        Text("Groups").receiptHeader()
                    }
                }

                if !archived.isEmpty {
                    Section {
                        Button(showsArchived ? "Hide archived" : "Show archived (\(archived.count))",
                               systemImage: "archivebox") { showsArchived.toggle() }
                            .buttonStyle(.receiptChip())
                            .receiptRow(rule: false)
                        if showsArchived {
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
                                    .tint(Theme.Color.swipeAction)
                                }
                            }
                        }
                    }
                }
            }
            .animation(.snappy, value: showsArchived)
            .receiptList()
            .navigationTitle("People")
            .toolbar {
                KittyMarkToolbarItem()
                if services.mail.isConnected { ActivityToolbarItem(services: services) }
                ToolbarItem(placement: .primaryAction) {
                    Menu("Add", systemImage: "plus") {
                        Button("Add a friend", systemImage: "person.badge.plus", action: addPerson)
                        Button("New group", systemImage: "person.3") { editingGroup = .new }
                            .disabled(friends.isEmpty)
                    }
                }
            }
            .alert("Add person", isPresented: $addingPerson) {
                TextField("Name", text: $name)
                TextField("Email (optional)", text: $email)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Cancel", role: .cancel) {}
                Button("Add") {
                    do { try services.people.add(name: name, email: email) } catch { self.error = error }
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

    /// "Rafi ... ৳1,240". VoiceOver hears which way it goes.
    private func personRow(_ person: Person, amount: Amounts? = nil, color: Color = Theme.Color.textPrimary,
                           spoken: String? = nil) -> some View {
        NavigationLink {
            PersonDetailView(person: person)
        } label: {
            AdaptiveRow(alignment: .center) {
                PersonLabel(person: person, showsAvatar: true)
            } trailing: {
                if let amount {
                    Text(amount.formatted())
                        .font(Theme.Font.amount)
                        .foregroundStyle(color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([person.displayName, spoken].compactMap { $0 }.joined(separator: ", "))
        }
        .receiptRow()
        .swipeActions {
            Button("Archive", systemImage: "archivebox") {
                do { try services.people.archive(person) } catch { self.error = error }
            }
            .tint(Theme.Color.swipeNeutral)
        }
    }

    private func addPerson() {
        name = ""
        email = ""
        addingPerson = true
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
