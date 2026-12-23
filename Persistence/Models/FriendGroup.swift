import Foundation
import SwiftData

extension KittySchemaV5 {
    /// A saved set of people ("Uni gang") for adding them to a hangout in one tap.
    @Model
    final class FriendGroup {
        var id: UUID = UUID()
        var name: String = ""
        var createdAt: Date = Date.now

        @Relationship(deleteRule: .cascade, inverse: \GroupMembership.group)
        var memberships: [GroupMembership]? = []

        init(name: String) {
            self.name = name
        }
    }

    @Model
    final class GroupMembership {
        var sortIndex: Int = 0
        var person: Person?
        var group: FriendGroup?

        init(person: Person, group: FriendGroup, sortIndex: Int) {
            self.person = person
            self.group = group
            self.sortIndex = sortIndex
        }
    }
}

extension KittySchemaV5.FriendGroup {
    /// Members in order, leaving out archived people.
    var people: [Person] {
        (memberships ?? [])
            .sorted { $0.sortIndex < $1.sortIndex }
            .compactMap(\.person)
            .filter { !$0.isArchived }
    }
}
