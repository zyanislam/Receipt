import Foundation
import SplitKit
import SwiftData
import Testing
@testable import Receipt

@MainActor
@Suite("Spending")
struct SpendingTests {
    let container: ModelContainer
    let people: PeopleService
    let hangouts: HangoutService
    let service: SpendingService
    let me: Person, ana: Person, rafi: Person
    let calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Dhaka")!
        return calendar
    }()

    init() throws {
        container = try AppEnvironment.makeModelContainer(inMemory: true)
        people = PeopleService(context: container.mainContext)
        hangouts = HangoutService(context: container.mainContext)
        service = SpendingService(context: container.mainContext, hangouts: hangouts)
        me = try people.ensureMe()
        ana = try people.add(name: "Ana")
        rafi = try people.add(name: "Rafi")
    }

    private func money(_ major: Int64) -> Money { Money(minor: major * 100) }

    private func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    @discardableResult
    private func hangout(_ title: String, _ date: Date, _ members: [Person], total: Int64, payer: Person? = nil,
                         currency: String = "USD", rules: [UUID: MemberRules] = [:]) throws -> Hangout {
        let hangout = try hangouts.create(title: title, date: date, people: members, currencyCode: currency)
        try hangouts.save(ExpenseDraft(id: UUID(), title: "Bill", total: money(total), payerID: (payer ?? me).id,
                                       participantIDs: Set(members.map(\.id)), memberRules: rules), in: hangout)
        return hangout
    }

    private func periods(_ span: SpendingPeriod.Span = .month, currency: String = "USD", now: Date) -> [SpendingPeriod] {
        service.spending().periods(by: span, currency: currency, now: now, calendar: calendar)
    }

    // MARK: What counts as spent

    @Test func itIsYourShareWhoeverPaid() throws {
        let mine = try hangout("Dinner", day(2026, 12, 1), [me, ana, rafi], total: 900)
        try hangout("Lunch", day(2026, 12, 2), [me, ana], total: 100, payer: ana)
        #expect(service.spending().entries.map(\.spent) == [money(50), money(300)])

        for transfer in try hangouts.calculate(mine).get().transfers { try hangouts.checkOff(transfer, in: mine) }
        #expect(service.spending().entries.map(\.spent) == [money(50), money(300)], "being paid back changes nothing")
    }

    @Test func hangoutsThatCostYouNothingAreLeftOut() throws {
        try hangout("Theirs", day(2026, 12, 1), [ana, rafi], total: 100, payer: ana)
        try hangout("Treated", day(2026, 12, 1), [me, ana], total: 100, payer: ana, rules: [me.id: MemberRules(coveredBy: ana.id)])
        _ = try hangouts.create(title: "Empty", date: day(2026, 12, 1), people: [me, ana], currencyCode: "USD")
        #expect(service.spending().entries.isEmpty)
        #expect(service.spending().uncounted == 0)
        #expect(periods(now: day(2026, 12, 5)).isEmpty)
    }

    @Test func treatingAFriendCounts() throws {
        try hangout("Dinner", day(2026, 12, 1), [me, ana, rafi], total: 900, rules: [ana.id: MemberRules(coveredBy: me.id)])
        #expect(service.spending().entries.map(\.spent) == [money(600)])
    }

    @Test func anIOUBelongsToWhoeverOwesIt() throws {
        let lent = try hangout("Lent", day(2026, 12, 2), [me, ana], total: 100,
                               rules: [ana.id: MemberRules(coveredBy: me.id, trackIOU: true)])
        let borrowed = try hangout("Borrowed", day(2026, 12, 1), [me, ana], total: 300, payer: ana,
                                   rules: [me.id: MemberRules(coveredBy: ana.id, trackIOU: true)])
        #expect(service.spending().entries.map(\.spent) == [money(50), money(150)])

        // Partly, then fully paid back.
        try hangouts.record(PaymentDraft(from: ana.id, to: me.id, amount: money(20), kind: .iou), in: lent)
        for transfer in try hangouts.calculate(borrowed).get().ious { try hangouts.checkOff(transfer, kind: .iou, in: borrowed) }
        #expect(service.spending().entries.map(\.spent) == [money(50), money(150)])
    }

    @Test func aHangoutThatCannotBeCalculatedIsCountedAsMissing() throws {
        try hangout("Fine", day(2026, 12, 1), [me, ana], total: 100)
        let broken = try hangout("Broken", day(2026, 12, 1), [me, ana], total: 100)
        try #require(broken.orderedExpenses.first).totalMinor = -1
        #expect(service.spending().uncounted == 1)
        #expect(service.spending().entries.map(\.hangout.title) == ["Fine"])
    }

    // MARK: Periods

    @Test func monthsRunToNowWithoutGaps() throws {
        try hangout("A", day(2026, 9, 30, hour: 23), [me, ana], total: 100)
        try hangout("B", day(2026, 11, 1, hour: 0), [me, ana], total: 300)
        try hangout("C", day(2026, 11, 20), [me, ana], total: 100)
        let months = periods(now: day(2027, 1, 2))
        #expect(months.map { calendar.component(.month, from: $0.start) } == [9, 10, 11, 12, 1])
        #expect(months.map(\.total) == [money(50), .zero, money(200), .zero, .zero])

        let years = periods(.year, now: day(2027, 1, 2))
        #expect(years.map { calendar.component(.year, from: $0.start) } == [2026, 2027])
        #expect(years.map(\.total) == [money(250), .zero])
    }

    @Test func aPlannedHangoutIsShownToo() throws {
        try hangout("Later", day(2027, 2, 1), [me, ana], total: 100)
        #expect(periods(now: day(2026, 12, 5)).map(\.total) == [money(50)])
    }

    @Test func currenciesAreNeverMixed() throws {
        try hangout("A", day(2026, 12, 1), [me, ana], total: 100, currency: "USD")
        try hangout("B", day(2026, 12, 2), [me, ana], total: 700, currency: "BDT")
        try hangout("C", day(2026, 12, 3), [me, ana], total: 300, currency: "BDT")
        #expect(service.spending().currencies == ["BDT", "USD"], "most used first")
        #expect(periods(currency: "BDT", now: day(2026, 12, 5)).map(\.total) == [money(500)])
        #expect(periods(currency: "USD", now: day(2026, 12, 5)).map(\.total) == [money(50)])
    }

    // MARK: Groups

    @Test func kindsAndFriends() throws {
        try hangout("Friday", day(2026, 12, 1), [me, ana], total: 2_000)
        try hangout("Pizza dinner", day(2026, 12, 2), [me, ana, rafi], total: 300)
        try hangout("Lunch", day(2026, 12, 3), [me, rafi], total: 100)
        try hangout("Movie", day(2026, 12, 4), [me, ana], total: 600)
        let month = try #require(periods(now: day(2026, 12, 5)).first)
        #expect(month.kinds.map(\.kind) == [.movie, .food, .other], "biggest first, the rest last")
        #expect(month.kinds.map(\.spent) == [money(300), money(150), money(1_000)])
        #expect(month.kinds.map(\.spent).sum() == month.total)
        #expect(month.friends.map(\.person.name) == ["Ana", "Rafi"])
        #expect(month.friends.map(\.spent) == [money(1_400), money(150)])
        #expect(month.friends.map(\.hangouts) == [3, 2])
    }
}
