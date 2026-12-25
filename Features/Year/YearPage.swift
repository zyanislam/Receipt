import Foundation
import SplitKit

/// The receipts a year becomes, in the order you swipe through them. Each says one thing.
enum YearPage: Int, CaseIterable, Identifiable {
    case numbers, biggest, friends, usual, fastest, goodbye

    var id: Int { rawValue }

    /// Every page starts in another design. You can change each one.
    var design: ReceiptDesign {
        switch self {
        case .numbers: .pop
        case .biggest: .gazette
        case .friends: .cherry
        case .usual: .bistro
        case .fastest: .arcade
        case .goodbye: .midnight
        }
    }

    /// Leaves out what there's too little to say about.
    static func pages(for year: YearSummary) -> [YearPage] {
        allCases.filter { page in
            switch page {
            case .numbers, .goodbye: true
            case .biggest: year.biggest != nil
            case .friends: (year.friends.first?.times ?? 0) > 1
            case .usual: usual(year) != nil
            case .fastest: year.fastest != nil
            }
        }
    }

    /// What you had most or, without items, what you mostly did.
    private static func usual(_ year: YearSummary) -> (top: String, times: Int, rest: [YearSummary.Count])? {
        if let top = year.items.first, top.times > 1 { return (top.name, top.times, Array(year.items.dropFirst().filter { $0.times > 1 }.prefix(4))) }
        if let top = year.kinds.first, top.times > 1 { return (top.kind.name, top.times, year.kinds.dropFirst().prefix(4).map { .init(name: $0.kind.name, times: $0.times) }) }
        return nil
    }

    // MARK: As a receipt

    /// - Parameters:
    ///   - showsNames: off, nobody can be recognised: not in a list, nor in a title like "Nadia's birthday".
    ///   - showsAmounts: off, no money anywhere, the barcode included.
    @MainActor
    func card(for year: YearSummary, showsNames: Bool, showsAmounts: Bool, locale: Locale = .current) -> ShareCard {
        let hider = NameHider(names: showsNames ? [] : year.knownNames)
        func times(_ count: Int) -> String { count == 1 ? String(localized: "once") : String(localized: "\(count) times") }
        func day(_ date: Date) -> String { date.formatted(.dateTime.day().month(.abbreviated).locale(locale)) }
        var card: ShareCard

        switch self {
        case .numbers:
            var lines = [ShareCard.Line(label: String(localized: "Friends"), amount: "\(year.friends.count)"),
                         ShareCard.Line(label: String(localized: "Bills"), amount: "\(year.bills)")]
            if showsAmounts { lines += year.spent.lines(locale: locale).map { .init(label: String(localized: "My share"), amount: $0) } }
            card = ShareCard(title: String(localized: "My \(String(year.year))"), items: lines, total: "\(year.hangouts)", wording: .init(
                above: String(localized: "All of"), headline: String(localized: "\(year.hangouts) hangouts in \(String(year.year))"),
                deck: String(localized: "And everyone got home all right."),
                items: String(localized: "What it took"), total: String(localized: "Hangouts"), emoji: "🎉"))

        case .biggest:
            guard let night = year.biggest else { return .empty }
            let formatter = MoneyFormatter(currencyCode: night.currency, locale: locale)
            let title = hider.shown(night.title, instead: String(localized: "One big night"))
            let shown = night.bills.prefix(night.bills.count > ShareCard.storyItems + 1 ? ShareCard.storyItems : night.bills.count)
            var lines = shown.map { ShareCard.Line(label: hider.shown($0.title, instead: String(localized: "Something good")), amount: showsAmounts ? formatter.string($0.amount) : "✓") }
            if shown.count < night.bills.count { lines.append(.init(label: String(localized: "and \(night.bills.count - shown.count) more"), amount: "")) }
            card = ShareCard(title: title, items: lines, total: showsAmounts ? formatter.string(night.total) : String(localized: "Priceless"), wording: .init(
                above: String(localized: "The big one"), headline: String(localized: "\(title): the big one"),
                deck: String(localized: "\(day(night.date)). \(night.people) people, and nobody wanted to go home."),
                items: nil, total: nil, emoji: night.kind.emoji))
            card.peopleCount = night.people

        case .friends:
            guard let top = year.friends.first else { return .empty }
            let title = showsNames ? top.name : String(localized: "My number one")
            let lines = year.friends.dropFirst().prefix(4).enumerated().map { index, friend in
                ShareCard.Line(label: showsNames ? friend.name : String(localized: "Number \(index + 2)"), amount: times(friend.times))
            }
            card = ShareCard(title: title, items: lines, total: times(top.times), wording: .init(
                above: String(localized: "Most seen"),
                headline: showsNames ? String(localized: "\(top.name) spotted \(times(top.times))") : String(localized: "Same friend spotted \(times(top.times))"),
                deck: String(localized: "Sources expect more of this next year."),
                items: String(localized: "Also starring"), total: String(localized: "Together"), emoji: "👑"))

        case .usual:
            guard let usual = Self.usual(year) else { return .empty }
            let title = hider.shown(usual.top, instead: String(localized: "A secret dish"))
            card = ShareCard(title: title, items: usual.rest.map { .init(label: hider.shown($0.name, instead: String(localized: "Another secret")), amount: times($0.times)) },
                             total: times(usual.times), wording: .init(
                above: String(localized: "The usual"), headline: String(localized: "\(title) wins again"),
                deck: String(localized: "The runners-up are asking for a recount."),
                items: String(localized: "Runners-up"), total: String(localized: "In all"), emoji: "🍽️"))

        case .fastest:
            guard let payer = year.fastest else { return .empty }
            let days = Int(payer.averageDays.rounded())
            let speed = days == 0 ? String(localized: "Same day") : days == 1 ? String(localized: "1 day") : String(localized: "\(days) days")
            var lines = [ShareCard.Line(label: String(localized: "Paid back"), amount: times(payer.payments))]
            if payer.sameDay > 0 && days > 0 { lines.append(.init(label: String(localized: "On the day itself"), amount: times(payer.sameDay))) }
            card = ShareCard(title: showsNames ? payer.name : String(localized: "You know who"), items: lines, total: speed, wording: .init(
                above: String(localized: "Fastest payer"),
                headline: showsNames ? String(localized: "\(payer.name) pays before anyone asks") : String(localized: "Mystery friend pays before anyone asks"),
                deck: String(localized: "Banks would like to know how."),
                items: String(localized: "Track record"), total: String(localized: "On average"), emoji: "⚡️"))

        case .goodbye:
            var lines = [ShareCard.Line(label: String(localized: "First one"), amount: day(year.first)),
                         ShareCard.Line(label: String(localized: "Last one"), amount: day(year.last))]
            if let month = year.busiestMonth { lines.append(.init(label: String(localized: "Busiest month"), amount: month.formatted(.dateTime.month(.wide).locale(locale)))) }
            card = ShareCard(title: String(localized: "See you in \(String(year.year + 1))"), items: lines, total: String(localized: "\(year.monthsOut) of 12"), wording: .init(
                above: String(localized: "That was \(String(year.year))"), headline: String(localized: "See you in \(String(year.year + 1))"),
                deck: String(localized: "This paper is taking the rest of the year off."),
                items: String(localized: "From start to finish"), total: String(localized: "Months out"), emoji: "👋"))
        }
        card.isStory = true
        card.date = String(year.year)
        // The title says it already.
        card.subtitle = self == .numbers || self == .goodbye ? "" : String(year.year)
        card.code = String(year.year)
        if self != .biggest { card.peopleCount = year.friends.count + 1 }
        // Counts, never amounts.
        card.number = "\(year.year)\(year.hangouts)\(year.friends.count)\(year.bills)"
        return card
    }
}

/// Keeps friends out of anything someone typed: "Nadia's birthday" has a name in it.
struct NameHider {
    private let words: Set<String>

    init(names: [String]) {
        words = Set(names.flatMap(Self.words).filter { $0.count > 1 })
    }

    func shown(_ text: String, instead: String) -> String {
        Self.words(text).contains(where: words.contains) ? instead : text
    }

    /// "Nadia's" is nadia, "Zoë" is zoe.
    private static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
            .replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "'s", with: " ")
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
            .flatMap { $0.hasSuffix("s") ? [$0, String($0.dropLast())] : [$0] }
    }
}
