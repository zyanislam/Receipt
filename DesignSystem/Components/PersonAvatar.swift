import SwiftUI

/// A round avatar: the person's emoji, or their initial on their colour.
struct PersonAvatar: View {
    let person: Person

    var body: some View {
        ZStack {
            Circle().fill(Theme.Color.avatar(person.colorSeed).opacity(0.2))
            if let emoji = person.emoji, !emoji.isEmpty {
                Text(emoji)
            } else {
                Text(initial)
                    .font(Theme.Font.avatar)
                    .foregroundStyle(Theme.Color.avatar(person.colorSeed))
            }
        }
        .frame(width: Theme.Size.avatar, height: Theme.Size.avatar)
        .accessibilityHidden(true)
    }

    private var initial: String {
        person.displayName.first.map { String($0).uppercased() } ?? "?"
    }
}

/// Avatar and name, with an optional line under the name.
struct PersonLabel: View {
    let person: Person
    var detail: String?

    var body: some View {
        HStack(spacing: Theme.Space.s + Theme.Space.xs) {
            PersonAvatar(person: person)
            VStack(alignment: .leading, spacing: 2) {
                Text(person.displayName)
                    .font(Theme.Font.body)
                    .foregroundStyle(Theme.Color.textPrimary)
                if let detail {
                    Text(detail)
                        .font(Theme.Font.caption)
                        .foregroundStyle(Theme.Color.textSecondary)
                }
            }
        }
    }
}
