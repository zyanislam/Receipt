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
    }

    enum Font {
        static let largeTitle = SwiftUI.Font.largeTitle.weight(.bold)
        static let title = SwiftUI.Font.title2.weight(.semibold)
        static let body = SwiftUI.Font.body
        /// Amounts use monospaced digits so columns line up.
        static let amount = SwiftUI.Font.title3.weight(.semibold).monospacedDigit()
        static let caption = SwiftUI.Font.caption
    }

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 16
        static let l: CGFloat = 24
        static let xl: CGFloat = 32
    }

    enum Radius {
        static let card: CGFloat = 16
        static let chip: CGFloat = 999
    }
}
