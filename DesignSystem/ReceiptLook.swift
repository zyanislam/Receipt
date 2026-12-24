import SwiftUI

/// Colours and lettering of a shared receipt. It's a picture that has to look the same wherever it's sent, so
/// unlike the rest of the app nothing here follows dark mode, contrast or text size.
struct ReceiptLook {
    enum Rule { case dashes, line, none }
    enum Leader { case dots, dashes, none }

    var ink: Color
    /// Small print. Dark enough to read on `paper`.
    var faint: Color
    var accent: Color
    var paper: Color
    /// Behind it, top to bottom.
    var backdrop: [Color]

    var title: Font
    var body: Font
    var strong: Font
    var amount: Font
    var total: Font
    var label: Font

    var rule = Rule.dashes
    var leader = Leader.dots

    private static func color(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
    private static func mono(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font { .system(size: size, weight: weight, design: .monospaced) }
    private static func sans(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight) }
    private static func round(_ size: CGFloat, _ weight: Font.Weight) -> Font { .system(size: size, weight: weight, design: .rounded) }
    private static func serif(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight, design: .serif) }
    private static func pen(_ size: CGFloat) -> Font { .custom("Noteworthy-Bold", fixedSize: size) }
    private static func wide(_ size: CGFloat) -> Font { .system(size: size, weight: .black).width(.expanded) }

    static let classic = ReceiptLook(
        ink: color(0x111111), faint: color(0x5E5E5E), accent: color(0x2747D9), paper: color(0xFFFFFF), backdrop: [color(0xF2F2F0), color(0xDCDCD8)],
        title: sans(28, .semibold), body: sans(17), strong: sans(17, .semibold), amount: mono(17), total: mono(28, .semibold), label: mono(12))
    static let midnight = ReceiptLook(
        ink: color(0xF5F4FF), faint: color(0xA7A3C9), accent: color(0x8EF0D0), paper: color(0x12101F), backdrop: [color(0x3B2A8C), color(0xC2417F)],
        title: round(30, .bold), body: round(17, .regular), strong: round(17, .semibold), amount: mono(16), total: mono(30, .bold), label: mono(12))
    static let bistro = ReceiptLook(
        ink: color(0x2A1614), faint: color(0x6E564F), accent: color(0x9B1116), paper: color(0xF6EFDF), backdrop: [color(0xB3151B), color(0x7D0D12)],
        title: round(38, .black), body: sans(15), strong: sans(15, .semibold), amount: sans(15, .semibold), total: round(30, .black), label: sans(12, .semibold),
        rule: .line, leader: .none)
    static let cherry = ReceiptLook(
        ink: color(0xFFF6EA), faint: color(0xFFD5CD), accent: color(0xFFF6EA), paper: color(0xB80F16), backdrop: [color(0xF3E6D3), color(0xE2C9A8)],
        title: round(36, .black), body: round(16, .regular), strong: round(16, .semibold), amount: round(16, .semibold), total: round(28, .black), label: round(14, .medium),
        rule: .line, leader: .none)
    static let ticket = ReceiptLook(
        ink: color(0x15171C), faint: color(0x666B78), accent: color(0x2747D9), paper: color(0xFFFFFF), backdrop: [color(0xF4F6FB), color(0xD9E3FA)],
        title: round(26, .bold), body: round(16, .regular), strong: round(16, .semibold), amount: round(16, .semibold), total: round(30, .bold), label: round(13, .regular),
        leader: .none)
    static let pop = ReceiptLook(
        ink: color(0x111111), faint: color(0x5F5A00), accent: color(0x111111), paper: color(0xFFF200), backdrop: [color(0x2A2A2A), color(0x161616)],
        title: sans(30, .black), body: sans(16), strong: sans(16, .bold), amount: sans(16, .bold), total: wide(30), label: sans(13, .medium),
        rule: .none, leader: .dashes)
    static let diner = ReceiptLook(
        ink: color(0x1D3FA8), faint: color(0x3D6B52), accent: color(0xC62828), paper: color(0xE9F3E4), backdrop: [color(0xD23B32), color(0xFFFFFF)],
        title: pen(26), body: pen(18), strong: pen(18), amount: pen(18), total: pen(30), label: sans(11, .bold),
        rule: .none, leader: .none)
    static let boarding = ReceiptLook(
        ink: color(0x14213D), faint: color(0x5B6785), accent: color(0xD6421A), paper: color(0xFFFFFF), backdrop: [color(0x5BB7F0), color(0xBDE5FB)],
        title: wide(40), body: sans(16), strong: sans(16, .semibold), amount: mono(16), total: mono(26, .bold), label: sans(11, .semibold))
    static let arcade = ReceiptLook(
        ink: color(0x7CF7FF), faint: color(0xB79CFF), accent: color(0xFF5CC8), paper: color(0x12062B), backdrop: [color(0x2B0B5E), color(0x07020F)],
        title: mono(26, .black), body: mono(15, .bold), strong: mono(15, .bold), amount: mono(15, .bold), total: mono(30, .black), label: mono(12, .bold),
        rule: .dashes, leader: .dots)
    static let gazette = ReceiptLook(
        ink: color(0x1C1712), faint: color(0x5E5346), accent: color(0x8C1C13), paper: color(0xF7F0DF), backdrop: [color(0xB5533C), color(0x7E2F22)],
        title: serif(32, .black), body: serif(16), strong: serif(16, .bold), amount: serif(16, .semibold), total: serif(28, .black), label: serif(12, .bold),
        rule: .line, leader: .dots)

    // Only one design uses each of these.
    static let arcadeScore = color(0xFFE94A)
    static let popShade = color(0xE0D400)
    static let ticketPanel = color(0xF3F6FC)
    static let holo = [color(0xFF9AD5), color(0xB9A5FF), color(0x8EF0D0)]
    static let masthead = Font.custom("Didot-Bold", fixedSize: 34)
    static let sign = Font.custom("SnellRoundhand-Black", fixedSize: 24)
    static let stamped = wide(38)
    static let emoji = Font.system(size: 54)
    static let script = Font.custom("SavoyeLetPlain", fixedSize: 34)
    static let small = sans(11, .medium)
}
