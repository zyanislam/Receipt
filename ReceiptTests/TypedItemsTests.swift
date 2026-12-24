import Foundation
import SplitKit
import SwiftData
import Testing
@testable import Receipt

/// Items typed in by hand, without a receipt.
@MainActor
@Suite("Typed items")
struct TypedItemsTests {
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
    }

    private func editor(_ expense: Expense? = nil) -> ExpenseEditorModel {
        ExpenseEditorModel(hangout: night, expense: expense, service: hangouts)
    }

    private func add(_ title: String, _ price: String, _ people: [Person] = [], to editor: ExpenseEditorModel) {
        editor.addItem()
        editor.items[editor.items.count - 1].title = title
        editor.items[editor.items.count - 1].amountText = price
        editor.items[editor.items.count - 1].members = Set(people.map(\.id))
    }

    private func owes(_ expense: Expense) throws -> [Int64] {
        let shares = try hangouts.calculate(night).get().expenseShares[ExpenseID(expense.id)]!
        return [me, ana, rafi].map { shares[MemberID($0.id)]!.minor }
    }

    @Test func theTotalFillsItselfIn() throws {
        let editor = editor()
        #expect(editor.canStartItems && !editor.showsItems && !editor.itemsDecide, "a quick expense stays quick")
        editor.addItem()
        #expect(editor.showsItems && !editor.canStartItems && editor.itemsDecide)
        #expect(editor.amount == nil && !editor.canSave)
        editor.removeItem(editor.items[0].id)
        add("Pizza", "14", [ana, rafi], to: editor)
        add("Tea", "6", to: editor)
        #expect(editor.amountText == "20" && editor.besidesItems == nil)
        try editor.save()
        let expense = try #require(night.orderedExpenses.first)
        #expect(expense.totalMinor == 2_000 && expense.itemsDecide)
        #expect(try owes(expense) == [200, 900, 900], "seven of the pizza and two of the tea")
        #expect(self.editor(expense).showsItems)
    }

    @Test func yourOwnTotalStays() throws {
        let editor = editor()
        add("Pizza", "14", [ana, rafi], to: editor)
        add("Tea", "6", to: editor)
        editor.amountText = "23"
        #expect(editor.besidesItems == Money(minor: 300))
        add("Cake", "2", to: editor)
        #expect(editor.amountText == "23" && editor.besidesItems == Money(minor: 100))
        editor.amountText = ""
        #expect(editor.amountText.isEmpty, "not while you're about to type")
        editor.items[2].amountText = "3"
        #expect(editor.amountText == "23", "left empty, it follows again: 14 + 6 + 3")

        let typedFirst = self.editor()
        typedFirst.amountText = "50"
        add("Pizza", "14", to: typedFirst)
        #expect(typedFirst.amountText == "50")
    }

    @Test func taxAndTipGoOnTopOfTheItems() throws {
        let editor = editor()
        editor.setUsesCalculator(true)
        editor.tipText = "10"
        add("Pizza", "14", [ana], to: editor)
        add("Tea", "6", to: editor)
        #expect(editor.subtotalText == "20" && editor.amount == Money(minor: 2_200))
        #expect(editor.besidesItems == Money(minor: 200))
        editor.setUsesCalculator(false)
        #expect(editor.amountText == "22")
        add("Cake", "5", to: editor)
        #expect(editor.amountText == "22", "the tip is in it now, so it's your own total")

        let later = self.editor()
        add("Pizza", "20", to: later)
        later.setUsesCalculator(true)
        later.tipText = "10"
        later.items[0].amountText = "30"
        #expect(later.amount == Money(minor: 3_300))
    }

    @Test func aSavedExpenseKeepsItsTotal() throws {
        let expense = try hangouts.save(ExpenseDraft(id: UUID(), title: "Food", total: Money(minor: 3_000), payerID: me.id,
                                                     participantIDs: Set(night.memberIDs)), in: night)
        #expect(try owes(expense) == [1_000, 1_000, 1_000])
        let editor = editor(expense)
        #expect(editor.canStartItems)
        add("Steak", "24", [ana], to: editor)
        #expect(editor.amountText == "30" && editor.besidesItems == Money(minor: 600))
        try editor.save()
        #expect(expense.totalMinor == 3_000 && expense.itemsDecide)
        #expect(try owes(expense) == [0, 3_000, 0], "it's the only item, so its tax and tip are hers")

        // Taking every item away brings back the equal split.
        let again = self.editor(expense)
        again.removeItem(again.items[0].id)
        #expect(!again.itemsDecide && again.showsItems)
        try again.save()
        #expect(expense.items?.isEmpty == true && !expense.itemsDecide)
        #expect(try owes(expense) == [1_000, 1_000, 1_000])
        #expect(self.editor(expense).canStartItems)
    }

    @Test func handSetAmountsStillWin() throws {
        let editor = editor()
        add("Pizza", "14", [ana, rafi], to: editor)
        add("Tea", "6", to: editor)
        editor.setRules(MemberRules(share: .fixed(Money(minor: 500))), for: rafi.id)
        try editor.save()
        let shares = try owes(try #require(night.orderedExpenses.first))
        #expect(shares[2] == 500 && shares.reduce(0, +) == 2_000)
    }

    /// They hold their parts as rules already. Linking them too would charge people twice.
    @Test func anOldScanIsNeverLinked() throws {
        let expense = try hangouts.save(ExpenseDraft(
            id: UUID(), title: "Old scan", total: Money(minor: 9_900), payerID: me.id, participantIDs: Set(night.memberIDs),
            memberRules: [ana.id: MemberRules(extras: [.init(title: "Steak", amount: Money(minor: 6_600))])],
            items: [ItemDraft(title: "Steak", amount: Money(minor: 6_000))]), in: night)
        let editor = editor(expense)
        #expect(!editor.canStartItems && !editor.itemsDecide)
        add("Salad", "30", [ana], to: editor)
        try editor.save()
        #expect(!expense.itemsDecide)
        #expect(try owes(expense) == [1_100, 7_700, 1_100])
    }
}
