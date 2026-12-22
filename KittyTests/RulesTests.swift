import Foundation
import SplitKit
import SwiftData
import Testing
@testable import Kitty

@MainActor
@Suite("Rules")
struct RulesTests {
    let container: ModelContainer
    let people: PeopleService
    let hangouts: HangoutService
    let me: Person, ana: Person, rafi: Person, sam: Person, tia: Person
    let hangout: Hangout

    init() throws {
        container = try AppEnvironment.makeModelContainer(inMemory: true)
        people = PeopleService(context: container.mainContext)
        hangouts = HangoutService(context: container.mainContext)
        me = try people.ensureMe()
        ana = try people.add(name: "Ana")
        rafi = try people.add(name: "Rafi")
        sam = try people.add(name: "Sam")
        tia = try people.add(name: "Tia")
        hangout = try hangouts.create(title: "Night out", date: .now, people: [me, ana, rafi, sam, tia], currencyCode: "USD")
    }

    private func money(_ major: Int64) -> Money { Money(minor: major * 100) }
    private func owes(_ person: Person) throws -> Money {
        try hangouts.calculate(hangout).get().responsibility[MemberID(person.id)] ?? .zero
    }

    private func draft(_ total: Int64, rules: [UUID: MemberRules] = [:], sharing: [Person]? = nil, id: UUID = UUID()) -> ExpenseDraft {
        ExpenseDraft(id: id, title: "Dinner", total: money(total), payerID: me.id,
                     participantIDs: Set((sharing ?? hangout.orderedPeople).map(\.id)), memberRules: rules)
    }

    // MARK: Expense rules

    @Test("E6 through the app: fixed, not sharing, extra item, covered")
    func everythingAtOnce() throws {
        let expense = try hangouts.save(draft(2000, rules: [
            me.id: MemberRules(share: .fixed(money(600))),
            tia.id: MemberRules(share: .notSharing),
            ana.id: MemberRules(extras: [.init(title: "Cocktail", amount: money(200))]),
            sam.id: MemberRules(coveredBy: rafi.id, trackIOU: true),
        ]), in: hangout)

        #expect(try owes(me) == money(600))
        #expect(try owes(ana) == money(600))
        #expect(try owes(rafi) == money(800))
        #expect(try owes(sam) == .zero)
        #expect(try owes(tia) == .zero)
        #expect(try hangouts.calculate(hangout).get().ious == [
            Transfer(from: MemberID(sam.id), to: MemberID(rafi.id), amount: money(400)),
        ])

        // Reopening the expense gives the same rules back.
        let reloaded = hangouts.memberRules(in: expense)
        #expect(reloaded[me.id]?.share == .fixed(money(600)))
        #expect(reloaded[tia.id]?.share == .notSharing)
        #expect(reloaded[ana.id]?.extras.map(\.title) == ["Cocktail"])
        #expect(reloaded[sam.id]?.coveredBy == rafi.id)
        #expect(reloaded[sam.id]?.trackIOU == true)
        #expect(reloaded[rafi.id] == nil)
    }

    @Test func editingReplacesRules() throws {
        let id = UUID()
        try hangouts.save(draft(1000, rules: [ana.id: MemberRules(share: .fixed(money(100)))], id: id), in: hangout)
        try hangouts.save(draft(1000, rules: [ana.id: MemberRules(share: .weight(hundredths: 200))], id: id), in: hangout)

        let expense = try #require(hangout.expenses?.first)
        #expect(expense.rules?.count == 1)
        #expect(hangouts.memberRules(in: expense)[ana.id]?.share == .weight(hundredths: 200))
        #expect(try owes(ana) == Money(minor: 33_334) || (try owes(ana)) == Money(minor: 33_333))
    }

    @Test func rulesForPeopleNotSharingAreDropped() throws {
        let expense = try hangouts.save(draft(
            900, rules: [tia.id: MemberRules(share: .fixed(money(100)))], sharing: [me, ana, rafi]
        ), in: hangout)
        #expect(expense.rules?.isEmpty == true)
        #expect(try owes(ana) == money(300))
    }

    @Test func impossibleRulesAreRejected() throws {
        #expect(throws: ServiceError.self) {
            try hangouts.save(draft(100, rules: [ana.id: MemberRules(share: .fixed(money(500)))]), in: hangout)
        }
        #expect(hangout.expenses?.isEmpty == true)
    }

    // MARK: Hangout rules

    @Test("E9 through the app: fixed for the night")
    func fixedForTheNight() throws {
        let four = [me, ana, rafi, sam]
        try hangouts.save(draft(1200, sharing: four), in: hangout)
        try hangouts.save(draft(400, sharing: four), in: hangout)
        try hangouts.saveHangoutRules(MemberRules(share: .fixed(money(250))), for: ana.id, in: hangout)

        #expect(try owes(ana) == money(250))
        #expect(try owes(rafi) == money(450))
        #expect(hangouts.hangoutRules(in: hangout)[ana.id]?.share == .fixed(money(250)))
        #expect(hangout.rules?.first?.kind == .fixedForHangout)
    }

    @Test func notSharingAllNightAndCoveredAllNight() throws {
        try hangouts.save(draft(1000), in: hangout)
        try hangouts.saveHangoutRules(MemberRules(share: .notSharing), for: tia.id, in: hangout)
        try hangouts.saveHangoutRules(MemberRules(coveredBy: rafi.id), for: sam.id, in: hangout)

        #expect(try owes(tia) == .zero)
        #expect(try owes(ana) == money(250))
        #expect(try owes(rafi) == money(500))
        #expect(!hangouts.canRemove(tia, from: hangout), "someone with rules can't be removed")

        // Setting someone back to equal removes their records.
        try hangouts.saveHangoutRules(MemberRules(), for: tia.id, in: hangout)
        #expect(hangouts.hangoutRules(in: hangout)[tia.id] == nil)
        #expect(try owes(tia) == money(200))
    }

    @Test func hangoutRulesArePreviewedBeforeSaving() throws {
        try hangouts.save(draft(1000), in: hangout)
        let tooMuch = MemberRules(share: .fixed(money(5000)))
        #expect(throws: ServiceError.self) { try hangouts.saveHangoutRules(tooMuch, for: ana.id, in: hangout) }
        #expect(hangout.rules?.isEmpty == true)

        let preview = try hangouts.previewHangoutRules(MemberRules(share: .fixed(money(400))), for: ana.id, in: hangout).get()
        #expect(preview.responsibility[MemberID(ana.id)] == money(400))
        #expect(hangout.rules?.isEmpty == true, "previewing doesn't save")
    }

    // MARK: Records

    @Test(arguments: [
        MemberRules(share: .weight(hundredths: 150)),
        MemberRules(share: .notSharing, extras: [.init(title: "Coffee", amount: Money(minor: 350))]),
        MemberRules(share: .fixed(Money(minor: 60_000)), coveredBy: UUID(), trackIOU: true),
    ])
    func recordsRoundTrip(rules: MemberRules) {
        let member = UUID()
        let records = rules.rules(for: member, scope: .expense).map { RuleRecord($0, scope: .expense) }
        #expect(MemberRules(records: records, member: member) == rules)
    }

    @Test func hangoutScopeUsesFixedForHangoutAndDropsExtras() {
        let member = UUID()
        let rules = MemberRules(share: .fixed(Money(minor: 100)), extras: [.init(title: "x", amount: Money(minor: 1))])
        #expect(rules.rules(for: member, scope: .hangout) == [.fixedForHangout(MemberID(member), Money(minor: 100))])
    }

    // MARK: Text

    @Test func ruleText() {
        let text = RuleText(hangout: hangout)
        #expect(RuleText.weight(150) == "1.5×")
        #expect(RuleText.weight(200) == "2×")
        #expect(text.line(.coveredBy(MemberID(rafi.id)), for: sam.id) == "Covered by Rafi")
        #expect(text.line(.hangoutAdjustment(for: MemberID(ana.id)), for: ana.id) == "Fixed total for the night")
        #expect(text.line(.hangoutAdjustment(for: MemberID(ana.id)), for: rafi.id) == "Making up Ana's fixed total")
        #expect(text.line(.equalShare(among: 4), for: ana.id) == "Equal share, split 4 ways")
        #expect(text.summary(MemberRules(), scope: .expense) == nil)
        #expect(text.summary(MemberRules(share: .notSharing), scope: .hangout) == "Not sharing tonight")
        let summary = text.summary(MemberRules(extras: [.init(title: "Cocktail", amount: money(200))], coveredBy: rafi.id), scope: .expense)
        #expect(summary == "Cocktail · Covered by Rafi")
    }
}

@Suite("Bill calculator")
struct BillCalculatorTests {
    @Test func taxAndTipOnTheSubtotal() {
        let inputs = BillCalculator.Inputs(subtotal: Money(minor: 10_000), taxBasisPoints: 750, tipBasisPoints: 1000)
        #expect(inputs.total == Money(minor: 11_750))
    }

    @Test func roundsHalfUp() {
        // 33.33 × 12.5% = 4.16625 → 4.17
        let inputs = BillCalculator.Inputs(subtotal: Money(minor: 3333), taxBasisPoints: 1250, tipBasisPoints: 0)
        #expect(inputs.total == Money(minor: 3750))
    }

    @Test(arguments: [("12.5", 1250), ("", 0), ("15%", 1500), (" 7 ", 700), ("0.25", 25)])
    func parsesPercentages(text: String, points: Int) {
        #expect(BillCalculator.basisPoints(from: text, locale: Locale(identifier: "en_US")) == points)
    }

    @Test(arguments: ["abc", "-1", "5000"])
    func rejectsBadPercentages(text: String) {
        #expect(BillCalculator.basisPoints(from: text, locale: Locale(identifier: "en_US")) == nil)
    }

    @Test func percentText() {
        #expect(BillCalculator.percentText(1250, locale: Locale(identifier: "en_US")) == "12.5")
        #expect(BillCalculator.percentText(1000, locale: Locale(identifier: "en_US")) == "10")
    }
}

@Suite("Rule form")
struct RulesFormStateTests {
    let formatter = MoneyFormatter(currencyCode: "USD", locale: Locale(identifier: "en_US"))

    @Test func roundTripsRules() {
        let rules = MemberRules(share: .fixed(Money(minor: 1250)), extras: [.init(title: "Tea", amount: Money(minor: 300))],
                                coveredBy: UUID(), trackIOU: true)
        let resolved = RulesFormState(rules, formatter: formatter).resolve(formatter: formatter)
        #expect(resolved.rules == rules)
        #expect(resolved.problem == nil)
    }

    @Test func weightOfOneIsEqual() {
        var state = RulesFormState(MemberRules(), formatter: formatter)
        state.shareKind = .weight
        #expect(state.resolve(formatter: formatter).rules.share == .equal)
        state.weight = 200
        #expect(state.resolve(formatter: formatter).rules.share == .weight(hundredths: 200))
    }

    @Test func unfinishedInputIsReported() {
        var state = RulesFormState(MemberRules(), formatter: formatter)
        state.shareKind = .fixed
        #expect(state.resolve(formatter: formatter).problem == "Enter the fixed amount.")
        state.fixedText = "5"
        state.extras = [.init(title: "Cake", amountText: "")]
        #expect(state.resolve(formatter: formatter).problem == "Enter an amount for Cake.")
        state.extras = [.init()]
        #expect(state.resolve(formatter: formatter).problem == nil, "empty rows are ignored")
    }

    @Test func trackingNeedsSomeoneCovering() {
        var state = RulesFormState(MemberRules(), formatter: formatter)
        state.trackIOU = true
        #expect(state.resolve(formatter: formatter).rules.trackIOU == false)
    }
}

@MainActor
@Suite("Expense editor")
struct ExpenseEditorModelTests {
    /// Kept alive for the test: freeing it destroys the models.
    let container: ModelContainer
    let hangouts: HangoutService
    let hangout: Hangout
    let me: Person, ana: Person

    init() throws {
        container = try AppEnvironment.makeModelContainer(inMemory: true)
        let people = PeopleService(context: container.mainContext)
        hangouts = HangoutService(context: container.mainContext)
        me = try people.ensureMe()
        ana = try people.add(name: "Ana")
        hangout = try hangouts.create(title: "Lunch", date: .now, people: [me, ana], currencyCode: "USD")
    }

    @Test func calculatorWorksOutTheTotalAndIsSaved() throws {
        let model = ExpenseEditorModel(hangout: hangout, expense: nil, service: hangouts)
        model.amountText = "100"
        model.setUsesCalculator(true)
        #expect(model.subtotalText == "100")
        model.taxText = "10"
        model.tipText = "15"
        #expect(model.amount == Money(minor: 12_500))
        #expect(model.share(for: ana.id) == Money(minor: 6_250))
        try model.save()

        let expense = try #require(hangout.expenses?.first)
        #expect(expense.totalMinor == 12_500)
        #expect(expense.subtotalMinor == 10_000)
        let reopened = ExpenseEditorModel(hangout: hangout, expense: expense, service: hangouts)
        #expect(reopened.usesCalculator)
        #expect(reopened.taxText == "10")
        reopened.setUsesCalculator(false)
        #expect(reopened.amountText == "125")
    }

    @Test func saveButtonSaysWhatsMissing() {
        let model = ExpenseEditorModel(hangout: hangout, expense: nil, service: hangouts)
        #expect(model.saveLabel == "Enter an amount")
        #expect(!model.canSave)
        model.amountText = "50"
        #expect(model.saveLabel.hasPrefix("Save ") && model.saveLabel.contains("50"))
        model.selectAll()
        #expect(model.saveLabel == "Pick who shares this")
        #expect(!model.canSave)
        #expect(!model.titleSuggestions.isEmpty)
        model.title = "Cab"
        #expect(model.titleSuggestions.isEmpty)
    }

    @Test func rulesChangeTheLivePreview() {
        let model = ExpenseEditorModel(hangout: hangout, expense: nil, service: hangouts)
        model.amountText = "50"
        model.setRules(MemberRules(share: .fixed(Money(minor: 1_000))), for: ana.id)
        #expect(model.share(for: ana.id) == Money(minor: 1_000))
        #expect(model.share(for: me.id) == Money(minor: 4_000))
        let summary = model.ruleSummary(for: ana.id) ?? ""
        #expect(summary.hasPrefix("Fixed ") && summary.contains("10"), "currency symbol depends on the region")

        model.setRules(MemberRules(share: .fixed(Money(minor: 9_000))), for: ana.id)
        #expect(model.problem?.contains("more than the total") == true)
        #expect(!model.canSave)

        model.setRules(MemberRules(), for: ana.id)
        #expect(model.ruleSummary(for: ana.id) == nil)
        #expect(model.canSave)
    }

    @Test func badPercentagesBlockSaving() {
        let model = ExpenseEditorModel(hangout: hangout, expense: nil, service: hangouts)
        model.setUsesCalculator(true)
        model.subtotalText = "20"
        model.taxText = "lots"
        #expect(model.problem == "Tax and tip are percentages, like 7.5.")
        #expect(!model.canSave)
    }
}
