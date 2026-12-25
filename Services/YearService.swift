import Foundation
import SplitKit
import SwiftData

/// One year of hangouts, for looking back on. Everything is worked out from what's saved; nothing is stored.
struct YearSummary {
    struct Count: Equatable {
        var name: String
        var times: Int
    }

    struct Night: Equatable {
        var title: String
        var date: Date
        var people: Int
        var kind: HangoutKind
        /// In the order they were bought.
        var bills: [(title: String, amount: Money)]
        var total: Money
        var currency: String

        static func == (a: Night, b: Night) -> Bool { a.title == b.title && a.date == b.date && a.total == b.total }
    }

    struct Payer: Equatable {
        var name: String
        var payments: Int
        var sameDay: Int
        /// Whole days between the hangout and the payment, on average.
        var averageDays: Double
    }

    var year: Int
    var hangouts = 0
    var bills = 0
    /// Your own share, whoever paid. Currencies are never added up.
    var spent = Amounts()
    /// Friends, most seen first.
    var friends: [Count] = []
    /// What you had, most often first. From scanned and typed items.
    var items: [Count] = []
    var kinds: [(kind: HangoutKind, times: Int)] = []
    var biggest: Night?
    var fastest: Payer?
    var first: Date
    var last: Date
    /// Its first moment. Nil when no month stands out.
    var busiestMonth: Date?
    /// Months with at least one hangout.
    var monthsOut = 0
    /// Everyone you know, there this year or not, to keep them out of titles.
    var knownNames: [String] = []
}

@MainActor
final class YearService {
    private let context: ModelContext
    private let hangouts: HangoutService

    /// Fewer than this isn't a year to look back on.
    static let fewest = 3
    /// A "fastest" that took longer would be no compliment.
    private static let fastEnough = 14.0

    init(context: ModelContext, hangouts: HangoutService) {
        self.context = context
        self.hangouts = hangouts
    }

    /// The year to look back on right now: this one from 20 December, last year's in January. Otherwise nil.
    static func inSeason(now: Date = .now, calendar: Calendar = .current) -> Int? {
        let day = calendar.dateComponents([.year, .month, .day], from: now)
        guard let year = day.year, let month = day.month, let date = day.day else { return nil }
        if month == 12 && date >= 20 { return year }
        return month == 1 ? year - 1 : nil
    }

    /// Nil when there were too few hangouts. The sample, archived ones and any still to come don't count.
    func summary(of year: Int, now: Date = .now, calendar: Calendar = .current) -> YearSummary? {
        let all = (try? context.fetch(FetchDescriptor<Hangout>(predicate: #Predicate { !$0.isArchived }, sortBy: [SortDescriptor(\.date)]))) ?? []
        let mine = all.filter { hangout in
            hangout.id != SampleData.hangoutID && calendar.component(.year, from: hangout.date) == year
                && calendar.startOfDay(for: hangout.date) <= now && !(hangout.expenses ?? []).isEmpty
                && hangout.orderedPeople.contains(where: \.isMe)
        }
        guard mine.count >= Self.fewest, let first = mine.first?.date, let last = mine.last?.date else { return nil }
        var summary = YearSummary(year: year, first: first, last: last)
        summary.hangouts = mine.count
        summary.bills = mine.map { $0.expenses?.count ?? 0 }.reduce(0, +)
        for hangout in mine {
            guard let me = hangout.orderedPeople.first(where: \.isMe), let result = try? hangouts.calculate(hangout).get() else { continue }
            summary.spent.add(SpendingService.spent(by: me.id, result, payments: hangout.payments ?? []), currency: hangout.currencyCode)
        }
        summary.friends = friends(mine)
        summary.items = items(mine)
        summary.kinds = kinds(mine)
        summary.biggest = biggest(mine)
        summary.fastest = fastest(mine, calendar)
        summary.busiestMonth = busiest(mine, calendar)
        summary.monthsOut = Set(mine.map { calendar.component(.month, from: $0.date) }).count
        summary.knownNames = ((try? context.fetch(FetchDescriptor<Person>())) ?? []).filter { !$0.isMe }.map(\.name)
        return summary
    }

    private func friends(_ hangouts: [Hangout]) -> [YearSummary.Count] {
        var seen: [UUID: YearSummary.Count] = [:]
        for person in hangouts.flatMap(\.orderedPeople) where !person.isMe {
            seen[person.id, default: .init(name: person.name, times: 0)].times += 1
        }
        return Self.sorted(Array(seen.values))
    }

    /// Only what you had yourself or shared with everyone.
    private func items(_ hangouts: [Hangout]) -> [YearSummary.Count] {
        var had: [String: YearSummary.Count] = [:]
        for hangout in hangouts {
            guard let me = hangout.orderedPeople.first(where: \.isMe)?.id else { continue }
            for expense in hangout.orderedExpenses where expense.participantIDs.isEmpty || expense.participantIDs.contains(me) {
                for item in expense.orderedItems where item.memberIDs.isEmpty || item.memberIDs.contains(me) {
                    let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
                    // "Item" stands for a price without a name.
                    guard title.filter(\.isLetter).count > 1, title != String(localized: "Item") else { continue }
                    let key = title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                    had[key, default: .init(name: title, times: 0)].times += 1
                }
            }
        }
        return Self.sorted(Array(had.values))
    }

    private func kinds(_ hangouts: [Hangout]) -> [(kind: HangoutKind, times: Int)] {
        let counts = Dictionary(grouping: hangouts) { HangoutKind(title: $0.title, expenses: $0.orderedExpenses.map(\.title)) }.mapValues(\.count)
        return counts.filter { $0.key != .other }.map { ($0.key, $0.value) }.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.rawValue < $1.0.rawValue }
    }

    /// In the currency used most: 4,000 yen isn't more than 100 dollars.
    private func biggest(_ hangouts: [Hangout]) -> YearSummary.Night? {
        let counts = hangouts.reduce(into: [String: Int]()) { $0[$1.currencyCode, default: 0] += 1 }
        guard let currency = counts.max(by: { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key })?.key else { return nil }
        let candidates = hangouts.filter { $0.currencyCode == currency }
        guard candidates.count > 1, let night = candidates.max(by: { $0.totalMinor < $1.totalMinor }) else { return nil }
        return .init(title: night.title, date: night.date, people: night.orderedPeople.count,
                     kind: HangoutKind(title: night.title, expenses: night.orderedExpenses.map(\.title)),
                     bills: night.orderedExpenses.map { ($0.title, Money(minor: $0.totalMinor)) },
                     total: Money(minor: night.totalMinor), currency: currency)
    }

    /// Who paid you back soonest. Needs two people to be a race. Counts days, which survive a backup; the time you
    /// tick something off says little about when they paid.
    private func fastest(_ hangouts: [Hangout], _ calendar: Calendar) -> YearSummary.Payer? {
        var waits: [UUID: (name: String, days: [Int])] = [:]
        for hangout in hangouts {
            guard let me = hangout.orderedPeople.first(where: \.isMe)?.id else { continue }
            for payment in hangout.payments ?? [] where payment.kind == .settlement && payment.toID == me {
                guard let friend = hangout.person(payment.fromID) else { continue }
                let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: hangout.date), to: calendar.startOfDay(for: payment.paidAt)).day ?? 0
                waits[friend.id, default: (friend.name, [])].days.append(max(0, days))
            }
        }
        guard waits.count > 1 else { return nil }
        let payers = waits.values.map { wait in
            YearSummary.Payer(name: wait.name, payments: wait.days.count, sameDay: wait.days.filter { $0 == 0 }.count,
                              averageDays: Double(wait.days.reduce(0, +)) / Double(wait.days.count))
        }
        let best = payers.min { a, b in
            if a.averageDays != b.averageDays { return a.averageDays < b.averageDays }
            return a.payments != b.payments ? a.payments > b.payments : a.name < b.name
        }
        return best.flatMap { $0.averageDays <= Self.fastEnough ? $0 : nil }
    }

    /// Only when one month really was the busiest.
    private func busiest(_ hangouts: [Hangout], _ calendar: Calendar) -> Date? {
        let months = Dictionary(grouping: hangouts) { calendar.dateInterval(of: .month, for: $0.date)?.start ?? $0.date }.mapValues(\.count)
        guard let most = months.values.max(), most > 1, months.values.filter({ $0 == most }).count == 1 else { return nil }
        return months.first { $0.value == most }?.key
    }

    private static func sorted(_ counts: [YearSummary.Count]) -> [YearSummary.Count] {
        counts.sorted { $0.times != $1.times ? $0.times > $1.times : $0.name < $1.name }
    }
}
