import Foundation
import SplitKit
import SwiftData
import Testing
@testable import Receipt

@MainActor
@Suite("Tracking")
struct TrackingTests {
    let container: ModelContainer
    let people: PeopleService
    let hangouts: HangoutService
    let ledger: LedgerService
    let me: Person, ana: Person, rafi: Person, sam: Person

    init() throws {
        container = try AppEnvironment.makeModelContainer(inMemory: true)
        people = PeopleService(context: container.mainContext)
        hangouts = HangoutService(context: container.mainContext)
        ledger = LedgerService(context: container.mainContext, hangouts: hangouts)
        me = try people.ensureMe()
        ana = try people.add(name: "Ana")
        rafi = try people.add(name: "Rafi")
        sam = try people.add(name: "Sam")
    }

    private func money(_ major: Int64) -> Money { Money(minor: major * 100) }

    @discardableResult
    private func hangout(_ title: String, _ members: [Person], total: Int64, payer: Person? = nil,
                         currency: String = "USD", rules: [UUID: MemberRules] = [:]) throws -> Hangout {
        let hangout = try hangouts.create(title: title, date: .now, people: members, currencyCode: currency)
        try hangouts.save(ExpenseDraft(id: UUID(), title: title, total: money(total), payerID: (payer ?? me).id,
                                       participantIDs: Set(members.map(\.id)), memberRules: rules), in: hangout)
        return hangout
    }

    // MARK: Partial payments

    @Test func partialPaymentLeavesTheRest() throws {
        let dinner = try hangout("Dinner", [me, ana, rafi], total: 900)
        try hangouts.record(PaymentDraft(from: ana.id, to: me.id, amount: money(100), method: " Cash ", note: ""), in: dinner)

        let result = try hangouts.calculate(dinner).get()
        #expect(result.transfers.contains(Transfer(from: MemberID(ana.id), to: MemberID(me.id), amount: money(200))))
        let payment = try #require(dinner.payments?.first)
        #expect(payment.method == "Cash")
        #expect(payment.note == nil)
        #expect(hangouts.status(for: dinner).paid == 0, "part-paid isn't paid")

        try hangouts.record(PaymentDraft(from: ana.id, to: me.id, amount: money(200)), in: dinner)
        #expect(hangouts.status(for: dinner).paid == 1)
    }

    @Test func settleProgressCountsWhatCameBack() throws {
        let dinner = try hangout("Dinner", [me, ana, rafi], total: 900)
        #expect(hangouts.status(for: dinner).mine == money(600))
        func progress() throws -> SettleProgress {
            SettleProgress(result: try hangouts.calculate(dinner).get(), payments: dinner.payments ?? [])
        }
        #expect(try progress().received == .zero)
        #expect(try progress().total == money(600))

        try hangouts.record(PaymentDraft(from: ana.id, to: me.id, amount: money(100)), in: dinner)
        #expect(try progress().received == money(100))
        #expect(try progress().total == money(600))
        #expect(hangouts.status(for: dinner).mine == money(500))

        let result = try hangouts.calculate(dinner).get()
        for transfer in result.transfers { try hangouts.checkOff(transfer, in: dinner) }
        #expect(try progress().fraction == 1)
        #expect(hangouts.status(for: dinner).mine == .zero)
    }

    @Test func settleUpStyleSwitchesOnTheSettleScreen() throws {
        let dinner = try hangout("Dinner", [me, ana, rafi], total: 900)
        try hangouts.save(ExpenseDraft(id: UUID(), title: "Dessert", total: money(300), payerID: ana.id,
                                       participantIDs: [ana.id, rafi.id], memberRules: [:]), in: dinner)
        #expect(try hangouts.calculate(dinner).get().transfers.count == 2, "fewest: Ana and Rafi each pay you")

        try hangouts.setSettleUpStyle(.direct, of: dinner)
        #expect(dinner.settlementStyle == "direct")
        let direct = try hangouts.calculate(dinner).get().transfers
        #expect(direct.count == 3)
        #expect(direct.contains(Transfer(from: MemberID(rafi.id), to: MemberID(ana.id), amount: money(150))))

        try hangouts.record(PaymentDraft(from: rafi.id, to: ana.id, amount: money(150)), in: dinner)
        try hangouts.setSettleUpStyle(.simplified, of: dinner)
        #expect(dinner.payments?.count == 1, "switching keeps recorded payments")
        #expect(hangouts.status(for: dinner).mine == money(600))
    }

    @Test func peopleAreGroupedByWhoOwes() throws {
        try hangout("Dinner", [me, ana], total: 100)
        try hangout("Cab", [me, rafi], total: 40, payer: rafi)
        // Ana owes you dollars, and you owe her euros: she's in both lists.
        try hangout("Paris", [me, ana], total: 60, payer: ana, currency: "EUR")
        let balances = ledger.ledger()
        let sections = PeopleSections(friends: [ana, rafi, sam]) { balances.person($0.id).withMe }

        #expect(sections.owesYou.map(\.person.name) == ["Ana"])
        #expect(sections.owesYou.first?.amount == Amounts(money(50), currency: "USD"))
        #expect(sections.youOwe.map(\.person.name) == ["Ana", "Rafi"])
        #expect(sections.youOwe.last?.amount == Amounts(money(20), currency: "USD"))
        #expect(sections.square.map(\.name) == ["Sam"])
    }

    @Test func badPaymentsAreRejected() throws {
        let dinner = try hangout("Dinner", [me, ana], total: 100)
        #expect(throws: ServiceError.invalidAmount) {
            try hangouts.record(PaymentDraft(from: ana.id, to: me.id, amount: .zero), in: dinner)
        }
        #expect(throws: ServiceError.invalidPayment) {
            try hangouts.record(PaymentDraft(from: ana.id, to: ana.id, amount: money(1)), in: dinner)
        }
        #expect(throws: ServiceError.invalidPayment) {
            try hangouts.record(PaymentDraft(from: sam.id, to: me.id, amount: money(1)), in: dinner)
        }
    }

    @Test func paymentMethodsRememberWhatWasUsed() throws {
        let dinner = try hangout("Dinner", [me, ana, rafi], total: 900)
        try hangouts.record(PaymentDraft(from: ana.id, to: me.id, amount: money(1), method: "bKash"), in: dinner)
        try hangouts.record(PaymentDraft(from: rafi.id, to: me.id, amount: money(1), method: "cash"), in: dinner)
        let methods = hangouts.paymentMethods()
        #expect(methods.first == "cash" || methods.first == "bKash")
        #expect(methods.contains("bKash"))
        #expect(methods.filter { $0.lowercased() == "cash" }.count == 1, "no duplicates")
        #expect(methods.contains("Bank transfer"))
    }

    // MARK: IOUs

    @Test func iousAreCheckedOffSeparately() throws {
        let dinner = try hangout("Dinner", [me, ana, rafi, sam], total: 1200,
                                 rules: [sam.id: MemberRules(coveredBy: rafi.id, trackIOU: true)])
        var result = try hangouts.calculate(dinner).get()
        let iou = try #require(result.ious.first)
        #expect(iou == Transfer(from: MemberID(sam.id), to: MemberID(rafi.id), amount: money(300)))

        try hangouts.checkOff(iou, kind: .iou, in: dinner)
        result = try hangouts.calculate(dinner).get()
        #expect(result.ious.isEmpty)
        #expect(result.net[MemberID(rafi.id)] == -money(600), "the hangout settlement is untouched")
        #expect(hangouts.status(for: dinner).paid == 0)
    }

    // MARK: Ledger

    @Test func balancesAcrossHangouts() throws {
        try hangout("Dinner", [me, ana, rafi], total: 900)              // Ana and Rafi owe me 300 each
        try hangout("Cab", [me, ana], total: 200, payer: ana)            // I owe Ana 100
        let lunch = try hangout("Lunch", [me, rafi], total: 100)         // Rafi owes me 50
        try hangouts.checkOff(try hangouts.calculate(lunch).get().transfers[0], in: lunch)

        let all = ledger.ledger()
        #expect(all.person(ana.id).withMe == Amounts(money(200), currency: "USD"))
        #expect(all.person(rafi.id).withMe == Amounts(money(300), currency: "USD"))
        #expect(all.person(ana.id).entries.map(\.hangout.title).sorted() == ["Cab", "Dinner"])
        #expect(all.person(sam.id).entries.isEmpty)
        #expect(all.owedToMe == Amounts(money(600), currency: "USD"))
        #expect(all.iOwe == Amounts(money(100), currency: "USD"))
        #expect(BalanceText.withMe(all.person(ana.id).withMe, locale: Locale(identifier: "en_US")) == "Owes you $200")
    }

    @Test func currenciesAreNeverAddedTogether() throws {
        try hangout("Dinner", [me, ana], total: 100)
        try hangout("Tea", [me, ana], total: 300, currency: "EUR")
        let withAna = ledger.ledger().person(ana.id).withMe
        #expect(withAna.byCurrency == ["USD": money(50), "EUR": money(150)])
        #expect(withAna.formatted(locale: Locale(identifier: "en_US")) == "€150 · $50")
    }

    @Test func owingSomeoneElseIsCounted() throws {
        try hangout("Cab", [me, ana, rafi], total: 300, payer: ana)
        let rafiLedger = ledger.ledger().person(rafi.id)
        #expect(rafiLedger.withMe.isZero)
        #expect(rafiLedger.owesAnyone == Amounts(money(100), currency: "USD"))
        #expect(BalanceText.withMe(ledger.ledger().person(ana.id).withMe, locale: Locale(identifier: "en_US")) == "You owe $100")
    }

    @Test func archivedHangoutsAreLeftOut() throws {
        let dinner = try hangout("Dinner", [me, ana], total: 100)
        dinner.isArchived = true
        #expect(ledger.ledger().owedToMe.isZero)
    }

    // MARK: Groups

    @Test func groups() throws {
        let group = try people.saveGroup(nil, name: " Uni gang ", people: [rafi, ana])
        #expect(group.name == "Uni gang")
        #expect(group.people.map(\.id) == [rafi.id, ana.id])

        try people.saveGroup(group, name: "Uni", people: [ana, sam])
        #expect(group.people.map(\.id) == [ana.id, sam.id])
        #expect(try container.mainContext.fetchCount(FetchDescriptor<GroupMembership>()) == 2)

        try people.archive(sam)
        #expect(group.people.map(\.id) == [ana.id], "archived people aren't offered")

        try people.deleteGroup(group)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<FriendGroup>()) == 0)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<GroupMembership>()) == 0)
        #expect(!ana.isArchived)
        #expect(throws: ServiceError.emptyName) { try people.saveGroup(nil, name: "", people: [ana]) }
    }

    // MARK: Search

    @Test func searchMatchesTitlesAndNames() throws {
        let dinner = try hangout("Dinner at Nando's", [me, ana, rafi], total: 100)
        #expect(HangoutSearch.matches(dinner, query: ""))
        #expect(HangoutSearch.matches(dinner, query: "nandos") == false)
        #expect(HangoutSearch.matches(dinner, query: "NANDO"))
        #expect(HangoutSearch.matches(dinner, query: "raf"))
        #expect(HangoutSearch.matches(dinner, query: "you"))
        #expect(!HangoutSearch.matches(dinner, query: "Sam"))

        let cafe = try hangout("Café", [me, ana], total: 10)
        #expect(HangoutSearch.matches(cafe, query: "cafe"), "accents are ignored")
    }

    @Test func hangoutsGetAPictureFromTheirWords() {
        #expect(HangoutKind(title: "Friday DINNER!") == .food)
        #expect(HangoutKind(title: "Cox's Bazar trip") == .beach, "not a bar")
        #expect(HangoutKind(title: "Friday", expenses: ["Tickets", "Taxi"]) == .ride)
        #expect(HangoutKind(title: "Movie night", expenses: ["Dinner"]) == .movie, "the title decides")
        #expect(HangoutKind(title: "Barbara's") == .other)
    }
}

@MainActor
@Suite("Settling someone's tab")
struct SettleTabTests {
    let container: ModelContainer
    let hangouts: HangoutService
    let me: Person, ana: Person, rafi: Person
    let night: Hangout

    init() throws {
        container = try AppEnvironment.makeModelContainer(inMemory: true)
        let people = PeopleService(context: container.mainContext)
        hangouts = HangoutService(context: container.mainContext)
        me = try people.ensureMe()
        ana = try people.add(name: "Ana")
        rafi = try people.add(name: "Rafi")
        night = try hangouts.create(title: "Night", date: .now, people: [me, ana, rafi], currencyCode: "USD")
        let all = Set(night.memberIDs)
        try hangouts.save(ExpenseDraft(id: UUID(), title: "Dinner", total: Money(minor: 9_000), payerID: me.id, participantIDs: all), in: night)
        try hangouts.save(ExpenseDraft(id: UUID(), title: "Cab", total: Money(minor: 6_000), payerID: ana.id, participantIDs: all), in: night)
    }

    private func result() throws -> HangoutResult { try hangouts.calculate(night).get() }

    /// Rafi owes two people: one swipe settles both, and one Undo takes both back.
    @Test(arguments: [SettleUpStyle.simplified, .direct]) func oneSwipeSettlesEverythingTheyOwe(style: SettleUpStyle) throws {
        try hangouts.setSettleUpStyle(style, of: night)
        let before = try result()
        #expect(before.transfers.filter { $0.from.rawValue == rafi.id }.count == 2)
        let payments = try hangouts.settle(rafi.id, in: night)
        #expect(payments.map(\.amountMinor).reduce(0, +) == 5_000 && payments.allSatisfy { $0.fromID == rafi.id && $0.kind == .settlement })
        #expect(try result().isSettled(MemberID(rafi.id)))
        #expect(try !result().transfers.contains { $0.from.rawValue == rafi.id })
        // Again does nothing.
        #expect(try hangouts.settle(rafi.id, in: night).isEmpty)
        // One of them was already unticked on the Settle up page.
        let ids = payments.map(\.id)
        try hangouts.undo(payments[0])
        try hangouts.undo(ids, in: night)
        try hangouts.undo(ids, in: night)
        #expect(try result() == before && (night.payments ?? []).isEmpty)
    }

    @Test func earlierPartPaymentsCountAndCreditorsHaveNothingToSettle() throws {
        try hangouts.record(PaymentDraft(from: rafi.id, to: me.id, amount: Money(minor: 1_500)), in: night)
        #expect(try hangouts.settle(rafi.id, in: night).map(\.amountMinor).reduce(0, +) == 3_500)
        #expect(try hangouts.settle(me.id, in: night).isEmpty)
    }
}
