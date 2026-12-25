import Foundation
import SplitKit
import SwiftData
import Testing
@testable import Receipt

@MainActor
@Suite("Year in receipts")
struct YearTests {
    let container: ModelContainer
    let hangouts: HangoutService
    let years: YearService
    let me: Person, nadia: Person, rafi: Person, tia: Person

    init() throws {
        container = try AppEnvironment.makeModelContainer(inMemory: true)
        let people = PeopleService(context: container.mainContext)
        hangouts = HangoutService(context: container.mainContext)
        years = YearService(context: container.mainContext, hangouts: hangouts)
        me = try people.ensureMe()
        nadia = try people.add(name: "Nadia")
        rafi = try people.add(name: "Rafi")
        tia = try people.add(name: "Tía")
    }

    private func day(_ month: Int, _ day: Int, _ year: Int = 2026) -> Date { Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: 20))! }
    private var newYearsEve: Date { day(12, 31) }

    @discardableResult
    private func night(_ title: String, _ date: Date, _ friends: [Person], _ total: Int64, currency: String = "USD", items: [ItemDraft] = [], bill: String = "Dinner") throws -> Hangout {
        let hangout = try hangouts.create(title: title, date: date, people: [me] + friends, currencyCode: currency)
        try hangouts.save(ExpenseDraft(id: UUID(), title: bill, total: Money(minor: total), payerID: me.id, participantIDs: Set(hangout.memberIDs),
                                       items: items.isEmpty ? nil : items, itemsDecide: !items.isEmpty), in: hangout)
        return hangout
    }

    private func item(_ title: String, _ who: [Person] = []) -> ItemDraft { ItemDraft(title: title, amount: Money(minor: 500), memberIDs: who.map(\.id)) }

    private func aYear() throws {
        try night("New Year brunch", day(1, 3), [nadia, rafi], 9_000, items: [item("Coffee"), item("Pancakes")])
        try night("Nadia's birthday", day(8, 14), [nadia, rafi, tia], 40_000, items: [item("coffee", [me]), item("Cake for Rafi")], bill: "Nadia’s cake")
        try night("Cinema", day(8, 20), [nadia], 3_000, items: [item("COFFEE"), item("Popcorn", [nadia])])
        try night("Paris", day(11, 2), [rafi], 99_999, currency: "EUR")
    }

    @Test func theNumbersAddUp() throws {
        try aYear()
        let year = try #require(years.summary(of: 2026, now: newYearsEve))
        #expect(year.hangouts == 4 && year.bills == 4)
        // Who had what decides: 30 for brunch, my own coffee (200) and a quarter of the cake (50), and half a coffee (7.50).
        // Half of Paris stays on its own.
        #expect(year.spent.lines(locale: Locale(identifier: "en_US")) == ["€500", "$287.50"])
        #expect(year.friends == [.init(name: "Nadia", times: 3), .init(name: "Rafi", times: 3), .init(name: "Tía", times: 1)])
        #expect(year.items.first == .init(name: "Coffee", times: 3), "however it's written, and only what I had")
        #expect(!year.items.contains { $0.name == "Popcorn" })
        #expect(year.biggest?.title == "Nadia's birthday", "999.99 euros isn't more than 400 dollars: they're not compared")
        #expect(year.first == day(1, 3) && year.last == day(11, 2) && year.monthsOut == 3)
        #expect(year.busiestMonth.map { Calendar.current.component(.month, from: $0) } == 8)
        #expect(YearPage.pages(for: year) == [.numbers, .biggest, .friends, .usual, .goodbye], "nobody has paid yet")
    }

    @Test func onlyThatYearAndOnlyWhatHappened() throws {
        try aYear()
        try night("Last year", day(12, 31, 2025), [nadia], 1_000)
        try night("Still to come", day(12, 31), [nadia], 1_000)
        let archived = try night("Put away", day(5, 5), [nadia], 1_000)
        archived.isArchived = true
        _ = try hangouts.create(title: "No bills", date: day(5, 6), people: [me, nadia])
        let sample = try night("Sample dinner", day(5, 7), [nadia], 1_000)
        sample.id = SampleData.hangoutID
        #expect(years.summary(of: 2026, now: day(12, 25))?.hangouts == 4)
        #expect(years.summary(of: 2025, now: day(12, 25)) == nil, "one hangout isn't a year")
        #expect(years.summary(of: 2024, now: day(12, 25)) == nil)
    }

    @Test func theFastestPayerIsNamedAndNobodyElse() throws {
        try aYear()
        let all = try container.mainContext.fetch(FetchDescriptor<Hangout>())
        func pay(_ title: String, _ who: Person, _ date: Date) throws {
            try hangouts.record(PaymentDraft(from: who.id, to: me.id, amount: Money(minor: 100), paidAt: date), in: all.first { $0.title == title }!)
        }
        try pay("New Year brunch", nadia, day(1, 3))
        #expect(years.summary(of: 2026, now: newYearsEve)?.fastest == nil, "one person isn't a race")
        try pay("New Year brunch", rafi, day(3, 3))
        try pay("Cinema", nadia, day(8, 22))
        let year = try #require(years.summary(of: 2026, now: newYearsEve))
        #expect(year.fastest == .init(name: "Nadia", payments: 2, sameDay: 1, averageDays: 1))
        let card = YearPage.fastest.card(for: year, showsNames: true, showsAmounts: true)
        #expect(card.title == "Nadia" && card.total == "1 day")
        #expect(!text(card).contains("Rafi"), "never who was slowest")
    }

    @Test func aSlowYearHasNoFastestPayer() throws {
        try aYear()
        let brunch = try container.mainContext.fetch(FetchDescriptor<Hangout>()).first { $0.title == "New Year brunch" }!
        for person in [nadia, rafi] { try hangouts.record(PaymentDraft(from: person.id, to: me.id, amount: Money(minor: 100), paidAt: day(3, 1)), in: brunch) }
        #expect(years.summary(of: 2026, now: newYearsEve)?.fastest == nil)
    }

    /// Everything any design could print.
    private func text(_ card: ShareCard) -> String {
        let words = card.wording.map { [$0.above, $0.headline, $0.deck, $0.items ?? "", $0.total ?? ""] } ?? []
        return ([card.title, card.subtitle, card.total, card.date, card.code, card.number] + words
            + (card.items + card.shares + card.transfers).flatMap { [$0.label, $0.note ?? "", $0.amount] }).joined(separator: "|")
    }

    @Test func nobodyIsRecognisedUntilYouSaySo() throws {
        try aYear()
        // Someone who wasn't there this year can still be in a title.
        try PeopleService(context: container.mainContext).add(name: "Omar")
        try night("Omar’s farewell", day(9, 9), [nadia], 90_000, bill: "Tias")
        for (who, date) in [(nadia, day(1, 3)), (rafi, day(1, 4))] {
            try hangouts.record(PaymentDraft(from: who.id, to: me.id, amount: Money(minor: 100), paidAt: date), in: try container.mainContext.fetch(FetchDescriptor<Hangout>()).first { $0.title == "New Year brunch" }!)
        }
        let year = try #require(years.summary(of: 2026, now: newYearsEve))
        #expect(YearPage.pages(for: year) == YearPage.allCases)
        let hidden = YearPage.allCases.map { text($0.card(for: year, showsNames: false, showsAmounts: true)) }.joined(separator: "|").folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        for name in ["nadia", "rafi", "tia", "omar"] { #expect(!hidden.contains(name), "\(name)") }
        let shown = YearPage.allCases.map { text($0.card(for: year, showsNames: true, showsAmounts: true)) }.joined()
        #expect(shown.contains("Nadia") && shown.contains("Omar’s farewell"))
    }

    @Test func noMoneyShowsUntilYouSaySo() throws {
        try aYear()
        let year = try #require(years.summary(of: 2026, now: newYearsEve)), us = Locale(identifier: "en_US")
        let hidden = YearPage.pages(for: year).map { text($0.card(for: year, showsNames: true, showsAmounts: false, locale: us)) }.joined(separator: "|")
        for money in ["$", "€", "400", "287", "500", "40000"] { #expect(!hidden.contains(money), "\(money)") }
        #expect(hidden.contains("Priceless"))
        let shown = YearPage.pages(for: year).map { text($0.card(for: year, showsNames: true, showsAmounts: true, locale: us)) }.joined()
        #expect(shown.contains("$287.50") && shown.contains("$400"))
        // The barcode is made of counts, whatever is shown.
        #expect(YearPage.biggest.card(for: year, showsNames: true, showsAmounts: true).number == YearPage.biggest.card(for: year, showsNames: false, showsAmounts: false).number)
    }

    @Test(arguments: [("Same place", "Same place"), ("Nadia's", "-"), ("NADIAS birthday", "-"), ("Dinner at Rafi’s", "-"), ("tia", "-"), ("Tiara party", "Tiara party"), ("", "")])
    func namesAreFoundInTitles(title: String, shown: String) {
        #expect(NameHider(names: ["Nadia", "Rafi", "Tía", "Sam", "J"]).shown(title, instead: "-") == shown)
    }

    @Test func theInvitationComesAroundNewYear() {
        #expect(YearService.inSeason(now: day(12, 19)) == nil)
        #expect(YearService.inSeason(now: day(12, 20)) == 2026 && YearService.inSeason(now: day(12, 31)) == 2026)
        #expect(YearService.inSeason(now: day(1, 1, 2027)) == 2026 && YearService.inSeason(now: day(1, 31, 2027)) == 2026)
        #expect(YearService.inSeason(now: day(2, 1, 2027)) == nil)
        let defaults = UserDefaults(suiteName: "year.\(UUID().uuidString)")!
        AppSettings(defaults: defaults).hiddenYear = 2026
        #expect(AppSettings(defaults: defaults).hiddenYear == 2026)
    }

    /// No items anywhere: it says what you mostly did instead. A quiet year keeps just the two that always work.
    @Test func quietYears() throws {
        for month in 1...3 { try night("Dinner \(month)", day(month, 1), [nadia], 1_000) }
        let year = try #require(years.summary(of: 2026, now: newYearsEve))
        #expect(YearPage.usual.card(for: year, showsNames: false, showsAmounts: false).title == "Food")
        #expect(year.busiestMonth == nil, "three months with one each")
    }
}
