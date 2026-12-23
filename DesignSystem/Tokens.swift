import SwiftUI
import UIKit

/// Design tokens for the Receipt look (docs/DESIGN.md): paper and ink, monospaced figures,
/// dashed rules. Views use only these and DesignSystem components, never raw values.
enum Theme {
    enum Color {
        /// Paper.
        static let background = dynamic(light: 0xFFFFFF, dark: 0x111111)
        /// Fields and sheets set slightly off the paper.
        static let surface = dynamic(light: 0xF2F2F0, dark: 0x000000)
        /// Ink.
        static let textPrimary = dynamic(light: 0x111111, dark: 0xF2F2F2)
        static let textSecondary = dynamic(light: 0x5E5E5E, dark: 0xA3A3A3, highLight: 0x3D3D3D, highDark: 0xC8C8C8)
        /// Owed to you, progress and links.
        static let accent = dynamic(light: 0x2747D9, dark: 0x8FA3FF)
        /// Money owed to you.
        static let positive = accent
        /// Money you owe.
        static let negative = dynamic(light: 0xB5470F, dark: 0xFF9F5A)
        /// The dot that says something is new.
        static let alert = dynamic(light: 0xC62828, dark: 0xFF6B6B)
        /// An `AttentionCard` and what's on it: white on blue, 7:1, the same in dark mode.
        static let attention = dynamic(light: 0x2747D9, dark: 0x2747D9)
        static let onAttention = dynamic(light: 0xFFFFFF, dark: 0xFFFFFF)
        /// Dashed rules between lines.
        static let separator = dynamic(light: 0xBDBDBD, dark: 0x3D3D3D, highLight: 0x767676, highDark: 0x8A8A8A)
        /// Dotted leaders between a label and its amount.
        static let leader = dynamic(light: 0x9A9A9A, dark: 0x5C5C5C, highLight: 0x666666, highDark: 0x9A9A9A)
        /// Empty cells of a progress bar.
        static let track = dynamic(light: 0xE4E4E4, dark: 0x2A2A2A, highLight: 0xC4C4C4, highDark: 0x444444)
        /// Filled buttons: ink on paper, reversed.
        static let buttonFill = textPrimary
        static let buttonText = background

        /// Behind swipe buttons. Their icons are always white, so these stay the same in dark mode,
        /// and every swipe button sets one: the app's ink tint would turn them white on white.
        static let swipeDelete = dynamic(light: 0xC62828, dark: 0xC62828)
        static let swipeAction = dynamic(light: 0x2747D9, dark: 0x2747D9)
        static let swipeNeutral = dynamic(light: 0x5E5E5E, dark: 0x5E5E5E)

        /// Kept for emoji-less avatars; Receipt draws them in ink.
        static func avatar(_ seed: Int) -> SwiftUI.Color { textPrimary }

        /// Light and dark values, with darker or lighter ones for Increase Contrast.
        /// Every text colour is at least 4.5:1 on paper and surface. Rules and leaders are
        /// decorative but reach 4:1 with Increase Contrast, when filled and empty progress
        /// cells stay 4:1 apart.
        private static func dynamic(light: UInt32, dark: UInt32,
                                    highLight: UInt32? = nil, highDark: UInt32? = nil) -> SwiftUI.Color {
            SwiftUI.Color(UIColor { traits in
                let high = traits.accessibilityContrast == .high
                if traits.userInterfaceStyle == .dark {
                    return UIColor(hex: high ? highDark ?? dark : dark)
                }
                return UIColor(hex: high ? highLight ?? light : light)
            })
        }
    }

    enum Font {
        static let largeTitle = SwiftUI.Font.system(.largeTitle, weight: .semibold)
        /// Screen and hangout titles.
        static let title = SwiftUI.Font.system(.title, weight: .semibold)
        /// Names and row titles.
        static let headline = SwiftUI.Font.system(.headline, weight: .semibold)
        static let body = SwiftUI.Font.body
        static let subheadline = SwiftUI.Font.system(.subheadline, design: .monospaced)
        /// Amounts: monospaced so columns line up.
        static let amount = SwiftUI.Font.system(.body, design: .monospaced, weight: .medium)
        static let amountLarge = SwiftUI.Font.system(.title, design: .monospaced, weight: .semibold)
        /// The amount on an `AttentionCard`.
        static let amountHero = SwiftUI.Font.system(.largeTitle, design: .monospaced, weight: .bold)
        /// Small capitals-style labels: section headers, dates, rule captions.
        static let label = SwiftUI.Font.system(.caption, design: .monospaced, weight: .medium)
        static let caption = SwiftUI.Font.system(.caption, design: .monospaced)
        /// Buttons and check boxes.
        static let button = SwiftUI.Font.system(.headline, weight: .semibold)
        static let chip = SwiftUI.Font.system(.subheadline, weight: .medium)
        static let callout = SwiftUI.Font.system(.subheadline, weight: .medium)
        /// Explanations under a section, in sentence case.
        static let footnote = SwiftUI.Font.footnote
        static let checkBox = SwiftUI.Font.system(.title2, weight: .regular)
        static let avatar = SwiftUI.Font.system(.footnote, design: .monospaced, weight: .semibold)
    }

    enum Tracking {
        /// Letter spacing for monospaced capitals.
        static let label: CGFloat = 0.9
    }

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 16
        static let l: CGFloat = 24
        static let xl: CGFloat = 32
    }

    enum Size {
        static let avatar: CGFloat = 30
        static let selectionMark: CGFloat = 30
        static let button: CGFloat = 54
        /// A small choice chip; its tap area is still `tapTarget`.
        static let chip: CGFloat = 34
        /// The thin "who has paid" meter on a hangout.
        static let meter: CGFloat = 4
        /// The mark on the first-run screen.
        static let heroMark: CGFloat = 72
        static let tapTarget: CGFloat = 44
        /// The mark in the navigation bar.
        static let navMark: CGFloat = 24
        static let progressCell: CGFloat = 12
        /// The shareable receipt image: paper width, and the height of its torn edge's teeth.
        static let shareCardWidth: CGFloat = 360
        static let tornEdge: CGFloat = 8
        static let progressCells = 20
    }

    enum Radius {
        static let card: CGFloat = 16
        static let button: CGFloat = 16
        static let avatar: CGFloat = 8
        static let chip: CGFloat = 17
    }

    enum Stroke {
        static let rule: CGFloat = 1
        static let dash: [CGFloat] = [4, 3]
        static let dot: [CGFloat] = [1, 3]
        static let button: CGFloat = 1.5
        static let stamp: CGFloat = 3
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}
