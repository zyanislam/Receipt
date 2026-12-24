import Foundation
import SwiftData
import Testing
@testable import Receipt

@MainActor
@Suite("Persistence")
struct PersistenceTests {
    @Test func storeOpensAndSavesAHangout() throws {
        let container = try AppEnvironment.makeModelContainer(inMemory: true)
        let context = container.mainContext

        let me = Person(name: "Me", isMe: true)
        let ana = Person(name: "Ana")
        let hangout = Hangout(title: "Dinner", currencyCode: "USD")
        context.insert(hangout)
        context.insert(Membership(person: ana, hangout: hangout, sortIndex: 1))
        context.insert(Membership(person: me, hangout: hangout, sortIndex: 0))

        let expense = Expense(title: "Dinner", totalMinor: 120_000, payerID: me.id)
        expense.hangout = hangout
        let rule = RuleRecord(kind: .fixed, scope: .expense, memberID: me.id)
        rule.amountMinor = 60_000
        rule.expense = expense
        context.insert(expense)
        context.insert(rule)
        try context.save()

        let saved = try #require(try context.fetch(FetchDescriptor<Hangout>()).first)
        #expect(saved.orderedMemberships.compactMap { $0.person?.name } == ["Me", "Ana"])
        #expect(saved.expenses?.first?.rules?.first?.kind == .fixed)
        #expect(saved.expenses?.first?.rules?.first?.amountMinor == 60_000)
        #expect(saved.rules?.isEmpty == true)
    }

    @Test func deletingAHangoutRemovesItsExpenses() throws {
        let container = try AppEnvironment.makeModelContainer(inMemory: true)
        let context = container.mainContext

        let hangout = Hangout(title: "Cab", currencyCode: "USD")
        context.insert(hangout)
        let expense = Expense(title: "Cab", totalMinor: 40_000, payerID: UUID())
        expense.hangout = hangout
        context.insert(expense)
        try context.save()

        context.delete(hangout)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<Expense>()) == 0)
    }
}
