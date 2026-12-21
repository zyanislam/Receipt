import Foundation
import SwiftData

/// Friends you split with. People are archived, never deleted, so history stays intact.
@MainActor
final class PeopleService {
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
        let me = Person(name: String(localized: "Me"), colorSeed: 0, isMe: true)
        context.insert(me)
        try context.save()
        return me
    }

    @discardableResult
    func add(name: String, emoji: String? = nil) throws -> Person {
        let name = try cleaned(name)
        let person = Person(name: name, emoji: emoji, colorSeed: Int.random(in: 0..<1000))
        context.insert(person)
        try context.save()
        return person
    }

    func rename(_ person: Person, to name: String) throws {
        person.name = try cleaned(name)
        try context.save()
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

    private func cleaned(_ name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ServiceError.emptyName }
        return trimmed
    }
}
