import SwiftUI

/// Design tokens. Neutral placeholders until the real design arrives (docs/DESIGN.md).
/// Views use only these and DesignSystem components, never raw values.
enum Theme {
    enum Color {
        static let background = SwiftUI.Color(.systemBackground)
        static let surface = SwiftUI.Color(.secondarySystemBackground)
        static let textPrimary = SwiftUI.Color.primary
        static let textSecondary = SwiftUI.Color.secondary
        static let accent = SwiftUI.Color.accentColor
        /// Money owed to you.
        static let positive = SwiftUI.Color.green
        /// Money you owe.
        static let negative = SwiftUI.Color.red
        static let separator = SwiftUI.Color(.separator)

        /// Avatar backgrounds, picked by a person's colour seed.
        static let avatars: [SwiftUI.Color] = [.blue, .orange, .pink, .purple, .teal, .indigo, .mint, .brown]
        static func avatar(_ seed: Int) -> SwiftUI.Color { avatars[abs(seed) % avatars.count] }
    }

    enum Font {
        static let largeTitle = SwiftUI.Font.largeTitle.weight(.bold)
        static let title = SwiftUI.Font.title2.weight(.semibold)
        static let body = SwiftUI.Font.body
        /// Amounts use monospaced digits so columns line up.
        static let amount = SwiftUI.Font.body.weight(.semibold).monospacedDigit()
        static let amountLarge = SwiftUI.Font.system(size: 40, weight: .bold, design: .rounded).monospacedDigit()
        static let headline = SwiftUI.Font.headline
        static let subheadline = SwiftUI.Font.subheadline
        static let avatar = SwiftUI.Font.system(size: 15, weight: .semibold, design: .rounded)
        static let caption = SwiftUI.Font.caption
    }

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 16
        static let l: CGFloat = 24
        static let xl: CGFloat = 32
    }

    enum Size {
        static let avatar: CGFloat = 32
        static let selectionMark: CGFloat = 22
    }

    enum Radius {
        static let card: CGFloat = 16
        static let chip: CGFloat = 999
    }
}
