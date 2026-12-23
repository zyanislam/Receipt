import Foundation
import SwiftData

extension KittySchemaV3 {
    @Model
    final class Person {
        var id: UUID = UUID()
        var name: String = ""
        var emoji: String?
        /// For payment emails. Optional, and only sent to the email service when you ask for a payment.
        var email: String?
        /// A small square JPEG made by `PhotoData`, without where or when it was taken.
        @Attribute(.externalStorage) var photo: Data?
        var colorSeed: Int = 0
        /// Exactly one person is "Me", the owner of the app.
        var isMe: Bool = false
        /// Archived people are hidden from pickers but kept for history. Never delete a person who has hangouts.
        var isArchived: Bool = false
        var createdAt: Date = Date.now

        @Relationship(deleteRule: .cascade, inverse: \Membership.person)
        var memberships: [Membership]? = []

        @Relationship(deleteRule: .cascade, inverse: \GroupMembership.person)
        var groupMemberships: [GroupMembership]? = []

        init(name: String, emoji: String? = nil, colorSeed: Int = 0, isMe: Bool = false) {
            self.name = name
            self.emoji = emoji
            self.colorSeed = colorSeed
            self.isMe = isMe
        }
    }
}

extension KittySchemaV3.Person {
    /// "You" for the owner, otherwise their name.
    var displayName: String { isMe ? String(localized: "You") : name }
}
