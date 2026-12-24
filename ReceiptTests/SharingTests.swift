import Foundation
import SplitKit
import SwiftData
import Testing
@testable import Receipt

@MainActor
@Suite("Settings")
struct SettingsTests {
    @Test func settingsAreSavedAndReadBack() throws {
        let suite = "receipt.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let settings = AppSettings(defaults: defaults)
        settings.currencyCode = "BDT"
        settings.rounding = .ten
        settings.settleUpStyle = .direct
        settings.paymentInstructions = "Cash please"
        #expect(settings.appearance == .system, "follows the iPhone until changed")
        settings.appearance = .dark

        let reread = AppSettings(defaults: defaults)
        #expect(reread.currencyCode == "BDT")
        #expect(reread.rounding == .ten)
        #expect(reread.settleUpStyle == .direct)
        #expect(reread.paymentInstructions == "Cash please")
        #expect(reread.appearance == .dark)
    }

    @Test func roundingUnitsFollowTheCurrency() {
        #expect(RoundingChoice.allCases.map { $0.unitMinor(exponent: 2) } == [1, 100, 500, 1000])
        #expect(RoundingChoice.allCases.map { $0.unitMinor(exponent: 0) } == [1, 1, 5, 10])
        #expect(RoundingChoice(unitMinor: 500, exponent: 2) == .five)
        #expect(RoundingChoice(unitMinor: 1, exponent: 0) == .exact)
        #expect(RoundingChoice(unitMinor: 7, exponent: 2) == nil)
    }

    @Test func newHangoutsUseTheDefaults() throws {
        let container = try AppEnvironment.makeModelContainer(inMemory: true)
        let settings = AppSettings.ephemeral()
        settings.currencyCode = "EUR"
        settings.rounding = .one
        settings.settleUpStyle = .direct
        let people = PeopleService(context: container.mainContext)
        let hangouts = HangoutService(context: container.mainContext, settings: settings)
        let hangout = try hangouts.create(title: "Tapas", date: .now, people: [try people.ensureMe(), try people.add(name: "Ana")])

        #expect(hangout.currencyCode == "EUR")
        #expect(hangout.roundingUnitMinor == 100)
        #expect(hangout.settlementStyle == "direct")
    }

    @Test func hangoutSettingsCanChangeUntilMoneyIsIn() throws {
        let container = try AppEnvironment.makeModelContainer(inMemory: true)
        let people = PeopleService(context: container.mainContext)
        let hangouts = HangoutService(context: container.mainContext)
        let me = try people.ensureMe()
        let ana = try people.add(name: "Ana")
        let rafi = try people.add(name: "Rafi")
        let hangout = try hangouts.create(title: "Lunch", date: .now, people: [me, ana, rafi], currencyCode: "USD")

        try hangouts.update(hangout, title: " Long lunch ", date: hangout.date, note: " Rooftop ",
                            currencyCode: "JPY", rounding: .exact, style: .simplified)
        #expect(hangout.title == "Long lunch")
        #expect(hangout.note == "Rooftop")
        #expect(hangout.currencyCode == "JPY")

        try hangouts.save(ExpenseDraft(id: UUID(), title: "Ramen", total: Money(minor: 1000), payerID: me.id,
                                       participantIDs: Set(hangout.memberIDs)), in: hangout)
        #expect(!hangouts.canChangeCurrency(of: hangout))
        #expect(throws: ServiceError.currencyLocked) {
            try hangouts.update(hangout, title: "Lunch", date: hangout.date, note: "",
                                currencyCode: "USD", rounding: .exact, style: .simplified)
        }

        // Rounding can still change, and the split follows.
        try hangouts.update(hangout, title: "Lunch", date: hangout.date, note: "",
                            currencyCode: "JPY", rounding: .ten, style: .simplified)
        let result = try hangouts.calculate(hangout).get()
        #expect(result.responsibility[MemberID(me.id)] == Money(minor: 340))
        #expect(result.responsibility[MemberID(ana.id)] == Money(minor: 330))
        #expect(hangout.note == nil)
    }
}

@MainActor
@Suite("Sharing and export")
struct SharingTests {
    let container: ModelContainer
    let hangouts: HangoutService
    let export: ExportService
    let me: Person, ana: Person, rafi: Person, sam: Person, tia: Person
    let dinner: Hangout
    let locale = Locale(identifier: "en_US")

    init() throws {
        container = try AppEnvironment.makeModelContainer(inMemory: true)
        let people = PeopleService(context: container.mainContext)
        hangouts = HangoutService(context: container.mainContext)
        export = ExportService(context: container.mainContext, hangouts: hangouts)
        me = try people.ensureMe()
        try people.rename(me, to: "Alex")
        ana = try people.add(name: "Ana")
        rafi = try people.add(name: "Rafi")
        sam = try people.add(name: "Sam")
        tia = try people.add(name: "Tia")

        let date = try #require(Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 20)))
        dinner = try hangouts.create(title: "Dinner", date: date, people: [me, ana, rafi, sam, tia], currencyCode: "USD")
        try hangouts.save(ExpenseDraft(
            id: UUID(), title: "Dinner", total: Money(minor: 200_000), payerID: me.id,
            participantIDs: Set(dinner.memberIDs),
            memberRules: [
                me.id: MemberRules(share: .fixed(Money(minor: 60_000))),
                tia.id: MemberRules(share: .notSharing),
                ana.id: MemberRules(extras: [.init(title: "Cocktail", amount: Money(minor: 20_000))]),
                sam.id: MemberRules(coveredBy: rafi.id),
            ]
        ), in: dinner)
    }

    private var summary: SummaryFormatter {
        SummaryFormatter(hangout: dinner, instructions: " Pay by bank transfer. ", locale: locale)
    }

    @Test func hangoutSummary() {
        let text = summary.hangoutText(hangouts.calculate(dinner))
        #expect(text == """
        Dinner · Dec 21, 2026
        Total: $2,000

        Alex: $600
        Ana: $600 (incl. Cocktail $200)
        Rafi: $800 (incl. Sam's $400)
        Sam: covered by Rafi

        Still to pay:
        • Rafi → Alex: $800
        • Ana → Alex: $600

        Pay by bank transfer.
        """)
    }

    @Test func shareCard() {
        let card = ShareCard(hangout: dinner, calculation: hangouts.calculate(dinner),
                             instructions: " Pay by bank transfer. ", locale: locale)
        #expect(card.title == "Dinner")
        #expect(card.subtitle == "Dec 21, 2026 · 5 people")
        #expect(card.items == [.init(label: "Dinner", note: "Alex", amount: "$2,000")])
        #expect(card.total == "$2,000")
        #expect(card.shares == [
            .init(label: "Alex", amount: "$600"),
            .init(label: "Ana", amount: "$600"),
            .init(label: "Rafi", amount: "$800"),
            .init(label: "Sam", note: "Covered by Rafi", amount: "$0"),
            .init(label: "Tia", amount: "$0"),
        ])
        #expect(card.transfers == [
            .init(label: "Rafi → Alex", amount: "$800"),
            .init(label: "Ana → Alex", amount: "$600"),
        ])
        #expect(card.instructions == "Pay by bank transfer.")
        #expect(!card.isSettled)
        #expect(card.fileName == "Dinner receipt.png")
    }

    @Test func personSummary() {
        #expect(summary.personText(ana, hangouts.calculate(dinner)) == """
        Hi Ana! For Dinner (Dec 21, 2026):
        • Cocktail: $200
        • Equal share, split 3 ways: $400
        Your share: $600
        Please pay Alex $600.

        Pay by bank transfer.
        """)
    }

    @Test func coveredPersonSummaryHasNothingToPay() {
        let text = summary.personText(sam, hangouts.calculate(dinner))
        #expect(text.contains("• Covered by Rafi: -$400"))
        #expect(text.contains("Your share: $0"))
        #expect(text.hasSuffix("You're all settled up. Thanks!"), "no payment instructions when there's nothing to pay")
    }

    @Test func settledSummary() throws {
        for transfer in try hangouts.calculate(dinner).get().transfers {
            try hangouts.checkOff(transfer, in: dinner)
        }
        #expect(summary.hangoutText(hangouts.calculate(dinner)).contains("Everyone's settled up."))
    }

    @Test func jsonExportIsACompleteCopy() throws {
        try hangouts.record(PaymentDraft(from: ana.id, to: me.id, amount: Money(minor: 10_000), method: "Cash"), in: dinner)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let data = try export.json(now: now)

        let archive = try ExportService.decoder().decode(ExportArchive.self, from: data)
        // Reading it back and writing it out again gives the same file (dates keep milliseconds).
        #expect(try ExportService.encoder().encode(archive) == data)
        #expect(archive.people.map(\.name).sorted() == ["Alex", "Ana", "Rafi", "Sam", "Tia"])
        let hangout = try #require(archive.hangouts.first)
        #expect(hangout.memberIDs.first == me.id)
        #expect(hangout.expenses.first?.totalMinor == 200_000)
        #expect(hangout.expenses.first?.rules.count == 4)
        #expect(hangout.payments.first?.method == "Cash")
        #expect(String(decoding: data, as: UTF8.self).contains("\"exportedAt\" : \"2027-01-15T08:00:00.000Z\""))
    }

    @Test func csvExportHasARowPerPerson() throws {
        try hangouts.rename(dinner, to: "Dinner, then \"drinks\"")
        let lines = try export.csv().split(separator: "\n").map(String.init)
        #expect(lines.first == "Hangout,Date,Currency,Person,Share,Paid for expenses,Balance,Status")
        #expect(lines.count == 6)
        #expect(lines.contains("\"Dinner, then \"\"drinks\"\"\",2026-12-21,USD,Rafi,800,0,-800,owes"))
        #expect(lines.contains("\"Dinner, then \"\"drinks\"\"\",2026-12-21,USD,Alex,600,2000,1400,gets back"))
        #expect(lines.contains("\"Dinner, then \"\"drinks\"\"\",2026-12-21,USD,Tia,0,0,0,square"))
    }
}
