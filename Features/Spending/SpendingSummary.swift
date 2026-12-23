import Foundation
import SplitKit

/// One month or year of spending, in one currency.
struct SpendingPeriod: Identifiable {
    enum Span: CaseIterable {
        case month, year

        var component: Calendar.Component { self == .month ? .month : .year }
        var label: String { self == .month ? String(localized: "Month") : String(localized: "Year") }
    }

    /// Its first moment.
    var start: Date
    var entries: [SpendingEntry] = []

    var id: Date { start }
    var total: Money { entries.map(\.spent).sum() }

    /// Biggest first. "Other" is always last: it isn't a kind, just the rest.
    var kinds: [(kind: HangoutKind, spent: Money)] {
        let groups = Dictionary(grouping: entries) {
            HangoutKind(title: $0.hangout.title, expenses: $0.hangout.orderedExpenses.map(\.title))
        }
        return groups.map { ($0, $1.map(\.spent).sum()) }.sorted { a, b in
            if (a.0 == .other) != (b.0 == .other) { return b.0 == .other }
            return a.1 != b.1 ? a.1 > b.1 : a.0.rawValue < b.0.rawValue
        }
    }

    /// What you spent at hangouts each friend was at too, biggest first. One hangout counts for everyone
    /// who was there, so these don't add up to `total`.
    var friends: [(person: Person, spent: Money, hangouts: Int)] {
        var rows: [UUID: (person: Person, spent: Money, hangouts: Int)] = [:]
        for entry in entries {
            for person in entry.hangout.orderedPeople where !person.isMe {
                let row = rows[person.id] ?? (person, .zero, 0)
                rows[person.id] = (person, row.spent + entry.spent, row.hangouts + 1)
            }
        }
        return rows.values.sorted { a, b in
            if a.spent != b.spent { return a.spent > b.spent }
            if a.person.name != b.person.name { return a.person.name < b.person.name }
            return a.person.id.uuidString < b.person.id.uuidString
        }
    }
}

extension Spending {
    /// Every month or year from the first hangout to now, oldest first. Ones without spending are there too,
    /// so the time between two bars is always the same.
    func periods(by span: SpendingPeriod.Span, currency: String, now: Date = .now,
                 calendar: Calendar = .current) -> [SpendingPeriod] {
        func start(_ date: Date) -> Date { calendar.dateInterval(of: span.component, for: date)?.start ?? date }
        let groups = Dictionary(grouping: entries.filter { $0.hangout.currencyCode == currency }) { start($0.hangout.date) }
        guard let first = groups.keys.min(), let latest = groups.keys.max() else { return [] }
        var periods: [SpendingPeriod] = []
        var date = first
        while date <= max(latest, start(now)) {
            periods.append(SpendingPeriod(start: date, entries: groups[date] ?? []))
            guard let next = calendar.date(byAdding: span.component, value: 1, to: date), next > date else { break }
            // Midnight can be missing on the day the clocks change.
            date = start(next)
        }
        return periods
    }
}
