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
        /// Cards lying on `surface`.
        static let card = dynamic(light: 0xFFFFFF, dark: 0x1A1A1A)
        /// The balance slip: ink-black paper, or white paper in the dark.
        static let slip = dynamic(light: 0x111111, dark: 0xF2F2F0)
        static let slipText = dynamic(light: 0xFFFFFF, dark: 0x111111)
        static let slipSecondary = dynamic(light: 0xB4B4B4, dark: 0x5E5E5E)
        static let slipPositive = dynamic(light: 0x9DB0FF, dark: 0x2747D9)
        static let slipNegative = dynamic(light: 0xFFAE73, dark: 0xB5470F)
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
        /// The camera is dark in both modes, so the receipt is what you see.
        static let cameraBackground = dynamic(light: 0x000000, dark: 0x000000)
        static let onCamera = dynamic(light: 0xFFFFFF, dark: 0xFFFFFF)
        /// Dashed rules between lines.
        static let separator = dynamic(light: 0xBDBDBD, dark: 0x3D3D3D, highLight: 0x767676, highDark: 0x8A8A8A)
        /// Dotted leaders between a label and its amount.
        static let leader = dynamic(light: 0x9A9A9A, dark: 0x5C5C5C, highLight: 0x666666, highDark: 0x9A9A9A)
        /// Empty cells of a progress bar.
        static let track = dynamic(light: 0xE4E4E4, dark: 0x2A2A2A, highLight: 0xC4C4C4, highDark: 0x444444)
        /// Bars you haven't picked: at least 3:1 on paper. The picked one is ink.
        /// Grey paper bits, seen on white and on grey.
        static let bit = dynamic(light: 0xA8A8A4, dark: 0x8A8A86)
        static let slipBar = dynamic(light: 0x707070, dark: 0x8A8A86, highLight: 0x9A9A9A, highDark: 0x6A6A66)
        /// Filled buttons: ink on paper, reversed.
        static let buttonFill = textPrimary
        static let buttonText = background

        /// Behind swipe buttons. Their icons are always white, so these stay the same in dark mode,
        /// and every swipe button sets one: the app's ink tint would turn them white on white.
        static let swipeDelete = dynamic(light: 0xC62828, dark: 0xC62828)
        static let swipeAction = dynamic(light: 0x2747D9, dark: 0x2747D9)

        /// Behind initials and pictures. Plain grey: colour is kept for money, and for people's own photos.
        static let quiet = dynamic(light: 0xE6E6E3, dark: 0x333333)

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
        static let pill = SwiftUI.Font.system(.footnote, weight: .semibold)
        static let callout = SwiftUI.Font.system(.subheadline, weight: .medium)
        /// Explanations under a section, in sentence case.
        static let footnote = SwiftUI.Font.footnote
        static let checkBox = SwiftUI.Font.system(.title2, weight: .regular)
        /// The initial on a big profile circle.
        static let initial = SwiftUI.Font.system(.title, weight: .semibold)
        static let avatar = SwiftUI.Font.system(.footnote, design: .monospaced, weight: .semibold)
    }

    enum Tracking {
        /// Letter spacing for monospaced capitals.
        static let label: CGFloat = 0.9
        /// The maker's name on the splash screen.
        static let maker: CGFloat = 4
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
        static let avatarLarge: CGFloat = 36
        /// A profile circle in the People grid, and at the top of someone's page.
        static let avatarProfile: CGFloat = 76
        static let avatarHero: CGFloat = 104
        /// The camera on a photo you can change.
        static let badge: CGFloat = 32
        /// The narrowest a column of the People grid gets.
        static let profileColumn: CGFloat = 96
        /// A receipt's small picture is as wide as `tile`; on its own page the photo is at most this tall.
        static let thumbnail: CGFloat = 60
        static let receiptPhoto: CGFloat = 360
        static let priceField: CGFloat = 110
        /// One line cut out of a receipt's photo.
        static let lineStrip: CGFloat = 72
        static let shutter: CGFloat = 74
        /// "Who's paying?": the widest the table gets, the bill in the middle, and each profile circle round it.
        static let table: CGFloat = 400
        static let tableBill: CGFloat = 150
        static let seat: CGFloat = 60
        /// A hangout's picture.
        static let tile: CGFloat = 46
        static let selectionMark: CGFloat = 30
        /// The tick over a row that was just paid, and the one when everybody is square.
        static let paidTick: CGFloat = 40
        static let paidTickLarge: CGFloat = 72
        static let button: CGFloat = 54
        /// A small choice chip; its tap area is still `tapTarget`.
        static let chip: CGFloat = 34
        static let tapTarget: CGFloat = 44
        /// The mark in the navigation bar.
        static let navMark: CGFloat = 24
        static let progressCell: CGFloat = 12
        /// The shareable receipt image: paper width, and the height of its torn edge's teeth.
        static let shareCardWidth: CGFloat = 360
        /// A phone's screen: three pixels to a point makes 1080 × 1920.
        static let story = CGSize(width: 360, height: 640)
        /// Where apps put their own buttons over a story.
        static let storyMargin: CGFloat = 70
        static let yearCard = CGSize(width: 38, height: 64)
        static let designThumbnail = CGSize(width: 66, height: 88)
        static let barcode: CGFloat = 52
        static let mascot = CGSize(width: 96, height: 104)
        static let ticketNotch: CGFloat = 12
        static let punch: CGFloat = 8
        static let checker: CGFloat = 24
        static let pixel: CGFloat = 3
        static let tornEdge: CGFloat = 8
        static let progressCells = 20
        /// Spending bars: how wide, how much room each gets (and can be tapped in), and the tallest.
        static let bar: CGFloat = 24
        static let barSlot: CGFloat = 50
        static let barChart: CGFloat = 110
        static let shareBar: CGFloat = 4
        static let paperBit: CGFloat = 12
    }

    enum Radius {
        static let card: CGFloat = 16
        static let button: CGFloat = 16
        static let avatar: CGFloat = 8
        static let tile: CGFloat = 12
        static let chip: CGFloat = 17
        /// The top of a bar. Its foot is square on the line.
        static let bar: CGFloat = 4
    }

    enum Stroke {
        static let rule: CGFloat = 1
        static let dash: [CGFloat] = [4, 3]
        static let dot: [CGFloat] = [1, 3]
        static let button: CGFloat = 1.5
        static let heavy: CGFloat = 3
        /// The ring round a profile circle: who owes whom.
        static let ring: CGFloat = 3
        /// Around each dot in an `AvatarStack`.
        static let stack: CGFloat = 2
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
