import SwiftUI

/// A small square stamp: the person's emoji, or their initial in ink.
struct PersonAvatar: View {
    let person: Person

    @ScaledMetric(relativeTo: .headline) private var size = Theme.Size.avatar

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Theme.Radius.avatar)
                .strokeBorder(Theme.Color.textPrimary, lineWidth: Theme.Stroke.rule)
            if let emoji = person.emoji, !emoji.isEmpty {
                Text(emoji)
            } else {
                Text(initial)
                    .font(Theme.Font.avatar)
                    .foregroundStyle(Theme.Color.avatar(person.colorSeed))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var initial: String {
        person.displayName.first.map { String($0).uppercased() } ?? "?"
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
