import SwiftUI

/// A person's profile circle.
struct PersonAvatar: View {
    let person: Person
    var size = Theme.Size.avatar

    var body: some View {
        ProfileCircle(photo: person.photo, name: person.displayName, seed: person.colorSeed, emoji: person.emoji, size: size)
    }
}

/// A photo, or an emoji or initial on the person's own paper colour.
struct ProfileCircle: View {
    var photo: Data?
    let name: String
    var seed = 0
    var emoji: String?
    var size = Theme.Size.avatar

    @ScaledMetric(relativeTo: .headline) private var scale = 1.0

    var body: some View {
        // Big circles already have room; only the small ones grow with the text.
        let side = size > Theme.Size.avatarLarge ? size : size * scale
        ZStack {
            Circle().fill(Theme.Color.tint(seed))
            if let photo, let image = PhotoCache.image(photo) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if let emoji, !emoji.isEmpty {
                Text(emoji).font(font)
            } else if let initial = name.trimmingCharacters(in: .whitespaces).first {
                Text(String(initial).uppercased())
                    .font(font)
                    .foregroundStyle(Theme.Color.onTint)
            } else {
                Image(systemName: "person.fill")
                    .font(font)
                    .foregroundStyle(Theme.Color.onTint)
            }
        }
        .frame(width: side, height: side)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }

    private var font: Font {
        size > Theme.Size.avatarLarge ? Theme.Font.initial : size > Theme.Size.avatar ? Theme.Font.headline : Theme.Font.avatar
    }
}

/// Who came, as overlapping dots: "+3" when there are too many to show.
struct AvatarStack: View {
    let people: [Person]
    var limit = 5

    var body: some View {
        HStack(spacing: -Theme.Space.s) {
            ForEach(people.prefix(limit)) { person in
                PersonAvatar(person: person)
                    .overlay { Circle().stroke(Theme.Color.card, lineWidth: Theme.Stroke.stack) }
            }
            if people.count > limit {
                Text("+\(people.count - limit)")
                    .font(Theme.Font.label)
                    .foregroundStyle(Theme.Color.textSecondary)
                    .padding(.leading, Theme.Space.m)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A few words on a soft background: where a hangout stands.
struct StatusPill: View {
    let text: String
    var symbol: String?
    let color: Color
    let background: Color

    var body: some View {
        HStack(spacing: Theme.Space.xs) {
            if let symbol { Image(systemName: symbol) }
            Text(text)
        }
        .font(Theme.Font.pill)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .foregroundStyle(color)
        .padding(.horizontal, Theme.Space.s + 3)
        .padding(.vertical, Theme.Space.xs + 2)
        .background(background, in: Capsule())
    }
}

/// A name, with an optional caption under it in monospaced capitals.
/// The avatar is for lists of people; on a bill the name stands alone.
struct PersonLabel: View {
    let person: Person
    var detail: String?
    var showsAvatar = false
    var detailColor = Theme.Color.textSecondary

    var body: some View {
        HStack(spacing: Theme.Space.s + Theme.Space.xs) {
            if showsAvatar { PersonAvatar(person: person) }
            VStack(alignment: .leading, spacing: 2) {
                Text(person.displayName)
                    .font(Theme.Font.headline)
                    .foregroundStyle(Theme.Color.textPrimary)
                if let detail {
                    ReceiptCaption(detail, color: detailColor)
                }
            }
        }
    }
}
