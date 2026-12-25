import Foundation
import SplitKit

/// What goes on the shareable receipt image: the bill, everyone's share and who still pays whom.
/// Uses real names, like the text summary, since it's sent to the group.
@MainActor
struct ShareCard: Equatable {
    struct Line: Equatable, Identifiable {
        var id = UUID()
        var label: String
        var note: String?
        var amount: String

        static func == (lhs: Line, rhs: Line) -> Bool {
            lhs.label == rhs.label && lhs.note == rhs.note && lhs.amount == rhs.amount
        }
    }

    var title: String
    /// "21 Dec 2026 · 4 people".
    var subtitle: String
    var items: [Line]
    var total: String
    var shares: [Line]
    var transfers: [Line]
    /// Set when the split can't be worked out; shares and transfers are then empty.
    var problem: String?
    var instructions: String?

    var isSettled: Bool { problem == nil && transfers.isEmpty && !isStory }

    // For the designs.
    var kind = HangoutKind.other
    var date = ""
    var peopleCount = 0
    /// Like an airport's: "ALP" for Alps weekend.
    var code = ""
    /// The day and the total as digits, for a number or a barcode that means something.
    var number = ""
    /// Made for anyone to see: see `story`.
    var isStory = false

    /// Other words than the design's own, for a receipt that isn't about one evening.
    struct Wording: Equatable {
        /// Small, over the title.
        var above: String
        /// For a newspaper.
        var headline: String
        var deck: String
        /// Nil keeps the design's word.
        var items: String?
        var total: String?
        var emoji: String
    }

    var wording: Wording?

    static let storyItems = 5

    /// The same evening without who was there, who paid and who owes whom.
    func story(showsAmounts: Bool) -> ShareCard {
        var story = self
        story.isStory = true
        story.shares = []
        story.transfers = []
        story.instructions = nil
        story.problem = nil
        story.items = items.prefix(items.count > Self.storyItems + 1 ? Self.storyItems : items.count).map {
            Line(label: $0.label, amount: showsAmounts ? $0.amount : "✓")
        }
        if story.items.count < items.count {
            story.items.append(Line(label: String(localized: "and \(items.count - story.items.count) more"), amount: ""))
        }
        if !showsAmounts {
            story.total = String(localized: "Priceless")
            // The total is in it.
            story.number = String(number.prefix(6))
        }
        return story
    }

    /// One that isn't a hangout: see `YearPage`.
    init(title: String, items: [Line], total: String, wording: Wording) {
        self.title = title
        self.items = items
        self.total = total
        self.wording = wording
        subtitle = ""
        shares = []
        transfers = []
    }

    static let empty = ShareCard(title: "", items: [], total: "", wording: .init(above: "", headline: "", deck: "", items: nil, total: nil, emoji: ""))

    init(hangout: Hangout, calculation: Result<HangoutResult, SplitError>, instructions: String,
         locale: Locale = .current) {
        let formatter = MoneyFormatter(currencyCode: hangout.currencyCode, locale: locale)
        let names = RuleText(hangout: hangout, locale: locale, usesRealNames: true)
        let date = hangout.date.formatted(.dateTime.day().month(.abbreviated).year().locale(locale))

        title = hangout.title
        kind = HangoutKind(title: hangout.title, expenses: hangout.orderedExpenses.map(\.title))
        self.date = date
        peopleCount = hangout.orderedPeople.count
        code = String(hangout.title.folding(options: .diacriticInsensitive, locale: locale).filter(\.isLetter).prefix(3)).uppercased()
        let day = Calendar.current.dateComponents([.day, .month, .year], from: hangout.date)
        number = String(format: "%02d%02d%02d", day.day ?? 0, day.month ?? 0, (day.year ?? 0) % 100) + String(hangout.totalMinor)
        subtitle = String(localized: "\(date) · \(hangout.orderedPeople.count) people")
        items = hangout.orderedExpenses.map { expense in
            let payers = expense.coPayerIDs.isEmpty ? names.name(expense.payerID)
                : ([expense.payerID] + hangout.memberIDs.filter(expense.coPayerIDs.contains)).map(names.name).formatted(.list(type: .and))
            let bill = expense.bill.map { MoneyFormatter(currencyCode: $0.currencyCode, locale: locale).string($0.total) }
            return Line(label: expense.title, note: [payers, bill].compactMap { $0 }.joined(separator: " · "),
                 amount: formatter.string(Money(minor: expense.totalMinor)))
        }
        total = formatter.string(Money(minor: hangout.totalMinor))
        let trimmed = instructions.trimmingCharacters(in: .whitespacesAndNewlines)
        self.instructions = trimmed.isEmpty ? nil : trimmed

        switch calculation {
        case .failure(let error):
            problem = SplitErrorText.message(for: error, in: hangout)
            shares = []
            transfers = []
        case .success(let result):
            problem = nil
            shares = hangout.orderedPeople.map { person in
                let member = MemberID(person.id)
                let owes = result.responsibility[member] ?? .zero
                var note: String?
                if owes.isZero {
                    let coverers = Set((result.explanations[member] ?? []).compactMap { line -> String? in
                        if case .coveredBy(let coverer) = line.kind { return names.name(coverer.rawValue) }
                        return nil
                    })
                    if !coverers.isEmpty {
                        note = String(localized: "Covered by \(coverers.sorted().formatted(.list(type: .and).locale(locale)))")
                    }
                }
                return Line(label: names.name(person.id), note: note, amount: formatter.string(owes))
            }
            transfers = result.transfers.map { transfer in
                Line(label: "\(names.name(transfer.from.rawValue)) → \(names.name(transfer.to.rawValue))",
                     amount: formatter.string(transfer.amount))
            }
        }
    }

    /// The file name for the image: "Dinner receipt.png".
    var fileName: String {
        let safe = title.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined(separator: " ")
        return String(localized: "\(safe) receipt.png")
    }
}
