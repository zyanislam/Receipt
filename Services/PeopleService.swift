import Foundation
import SwiftData

/// Friends you split with. People are archived, never deleted, so history stays intact.
@MainActor
final class PeopleService {
    /// Your name until you change it.
    static let defaultMyName = String(localized: "Me")

    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    /// The owner of the app. Created on first launch.
    @discardableResult
    func ensureMe() throws -> Person {
        var descriptor = FetchDescriptor<Person>(predicate: #Predicate { $0.isMe })
        descriptor.fetchLimit = 1
        if let me = try context.fetch(descriptor).first { return me }
        let me = Person(name: Self.defaultMyName, colorSeed: 0, isMe: true)
        context.insert(me)
        try context.save()
        return me
    }

    @discardableResult
    func add(name: String, emoji: String? = nil, email: String = "", photo: Data? = nil) throws -> Person {
        let name = try cleaned(name)
        let email = try EmailAddress.cleaned(email)
        let person = Person(name: name, emoji: emoji, colorSeed: Int.random(in: 0..<1000))
        person.email = email
        person.photo = try photo.map(profilePhoto)
        context.insert(person)
        try context.save()
        return person
    }

    func rename(_ person: Person, to name: String) throws {
        person.name = try cleaned(name)
        try context.save()
    }

    /// Empty removes it.
    func setEmail(_ email: String, of person: Person) throws {
        person.email = try EmailAddress.cleaned(email)
        try context.save()
    }

    /// Nil goes back to their initial.
    func setPhoto(_ data: Data?, of person: Person) throws {
        person.photo = try data.map(profilePhoto)
        try context.save()
    }

    private func profilePhoto(_ data: Data) throws -> Data {
        guard let photo = PhotoData.profile(from: data) else { throw ServiceError.notAPhoto }
        return photo
    }

    func archive(_ person: Person) throws {
        guard !person.isMe else { throw ServiceError.cannotArchiveMe }
        person.isArchived = true
        try context.save()
    }

    func restore(_ person: Person) throws {
        person.isArchived = false
        try context.save()
    }

    // MARK: Groups

    /// Saves a group with these people, in this order. Pass an existing group to edit it.
    @discardableResult
    func saveGroup(_ group: FriendGroup?, name: String, people: [Person]) throws -> FriendGroup {
        let name = try cleaned(name)
        let group = group ?? {
            let new = FriendGroup(name: name)
            context.insert(new)
            return new
        }()
        group.name = name
        for membership in group.memberships ?? [] { context.delete(membership) }
        for (index, person) in people.enumerated() {
            context.insert(GroupMembership(person: person, group: group, sortIndex: index))
        }
        try context.save()
        return group
    }

    func deleteGroup(_ group: FriendGroup) throws {
        context.delete(group)
        try context.save()
    }

    private func cleaned(_ name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ServiceError.emptyName }
        return trimmed
    }
}
