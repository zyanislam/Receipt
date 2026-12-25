import SwiftData
import SwiftUI

struct PeopleView: View {
    @Environment(AppServices.self) private var services
    @Query(sort: \Person.name) private var people: [Person]
    @Query(sort: \FriendGroup.name) private var groups: [FriendGroup]
    /// Recalculate balances when any hangout changes.
    @Query private var hangouts: [Hangout]

    /// A new one each time, so adding two friends in a row starts empty.
    @State private var addingPerson: Fresh?
    @State private var showsArchived = false
    @State private var editingGroup: GroupTarget?
    @State private var error: Error?

    struct Fresh: Identifiable { let id = UUID() }

    enum GroupTarget: Identifiable {
        case new(UUID)
        case edit(FriendGroup)

        var id: String {
            switch self {
            case .new(let id): id.uuidString
            case .edit(let group): group.id.uuidString
            }
        }
    }

    var body: some View {
        let ledger = services.ledger.ledger()
        let sections = PeopleSections(friends: friends) { ledger.person($0.id).withMe }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    if friends.isEmpty {
                        ContentUnavailableView {
                            Label("No friends yet", systemImage: "person.2")
                        } actions: {
                            Button("Add a friend", systemImage: "plus") { addingPerson = Fresh() }
                                .buttonStyle(.receiptChip(isOn: true))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    if !sections.owesYou.isEmpty {
                        grid("Owes you") {
                            ForEach(sections.owesYou) { row in
                                profile(row.person, amount: row.amount, color: Theme.Color.positive,
                                        spoken: String(localized: "owes you \(row.amount.formatted())"))
                            }
                        }
                    }
                    if !sections.youOwe.isEmpty {
                        grid("You owe") {
                            ForEach(sections.youOwe) { row in
                                profile(row.person, amount: row.amount, color: Theme.Color.negative,
                                        spoken: String(localized: "you owe them \(row.amount.formatted())"))
                            }
                        }
                    }
                    if !sections.square.isEmpty {
                        grid("All square") {
                            ForEach(sections.square) { profile($0) }
                        }
                    }
                    if !groups.isEmpty { groupCards }
                    if !archived.isEmpty {
                        VStack(alignment: .leading, spacing: Theme.Space.s) {
                            Button(showsArchived ? "Hide archived" : "Show archived (\(archived.count))",
                                   systemImage: "archivebox") { showsArchived.toggle() }
                                .buttonStyle(.receiptChip())
                            if showsArchived {
                                grid("Archived") {
                                    ForEach(archived) { profile($0).opacity(0.6) }
                                }
                            }
                        }
                    }
                }
                .padding(Theme.Space.m)
                .animation(.snappy, value: showsArchived)
            }
            .background(Theme.Color.surface)
            .navigationTitle("People")
            .toolbar {
                AppMarkToolbarItem()
                if services.mail.isConnected { ActivityToolbarItem(services: services) }
                ToolbarItem(placement: .primaryAction) {
                    Menu("Add", systemImage: "plus") {
                        Button("Add a friend", systemImage: "person.badge.plus") { addingPerson = Fresh() }
                        Button("New group", systemImage: "person.3") { editingGroup = .new(UUID()) }
                            .disabled(friends.isEmpty)
                    }
                }
            }
            .sheet(item: $addingPerson) { NewPersonView().id($0.id) }
            .sheet(item: $editingGroup) { target in
                switch target {
                case .new: GroupEditorView(group: nil).id(target.id)
                case .edit(let group): GroupEditorView(group: group).id(target.id)
                }
            }
            .errorAlert($error)
        }
    }

    private func grid(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            Text(title).receiptHeader()
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: Theme.Size.profileColumn), spacing: Theme.Space.s, alignment: .top)],
                      spacing: Theme.Space.m + 4) {
                content()
            }
        }
    }

    /// A profile circle, ringed in blue or orange when something's open, with the name and amount under it.
    private func profile(_ person: Person, amount: Amounts? = nil, color: Color = Theme.Color.separator,
                         spoken: String? = nil) -> some View {
        NavigationLink {
            PersonDetailView(person: person)
        } label: {
            VStack(spacing: Theme.Space.xs + 2) {
                PersonAvatar(person: person, size: Theme.Size.avatarProfile)
                    .padding(Theme.Space.xs + 1)
                    .overlay {
                        if amount != nil { Circle().strokeBorder(color, lineWidth: Theme.Stroke.ring) }
                    }
                Text(person.displayName)
                    .font(Theme.Font.callout)
                    .foregroundStyle(Theme.Color.textPrimary)
                    .lineLimit(2)
                if let amount {
                    // A line for each currency.
                    ForEach(amount.lines(), id: \.self) { line in
                        Text(line)
                            .font(Theme.Font.label)
                            .foregroundStyle(color)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel([person.displayName, spoken].compactMap { $0 }.joined(separator: ", "))
        .contextMenu {
            if person.isArchived {
                Button("Restore", systemImage: "arrow.uturn.backward") { run { try services.people.restore(person) } }
            } else {
                Button("Archive", systemImage: "archivebox") { run { try services.people.archive(person) } }
            }
        }
    }

    private var groupCards: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s + 2) {
            Text("Groups").receiptHeader()
                .accessibilityAddTraits(.isHeader)
            ForEach(groups) { group in
                Button { editingGroup = .edit(group) } label: {
                    AdaptiveRow(alignment: .center) {
                        Text(group.name)
                            .font(Theme.Font.headline)
                            .foregroundStyle(Theme.Color.textPrimary)
                    } trailing: {
                        AvatarStack(people: group.people)
                    }
                    .padding(Theme.Space.m)
                    .background(Theme.Color.card, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(group.name), \(group.people.count) people")
            }
        }
    }

    private func run(_ action: () throws -> Void) {
        do { try action() } catch { self.error = error }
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
