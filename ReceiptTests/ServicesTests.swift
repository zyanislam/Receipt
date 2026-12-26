import Foundation
import SplitKit
import SwiftData
import Testing
@testable import Receipt

@MainActor
@Suite("Services")
struct ServicesTests {
    let container: ModelContainer
    let people: PeopleService
    let hangouts: HangoutService
    let me: Person
    let ana: Person
    let rafi: Person
    let sam: Person

    init() throws {
        container = try AppEnvironment.makeModelContainer(inMemory: true)
        people = PeopleService(context: container.mainContext)
        hangouts = HangoutService(context: container.mainContext)
        me = try people.ensureMe()
        ana = try people.add(name: "Ana")
        rafi = try people.add(name: "Rafi")
        sam = try people.add(name: "Sam")
    }

    private func dinner(_ hangout: Hangout, total: Int64 = 120_000, payer: Person? = nil, sharing: [Person]? = nil) throws -> Expense {
        try hangouts.save(ExpenseDraft(
            id: UUID(), title: "Dinner", total: Money(minor: total), payerID: (payer ?? me).id,
            participantIDs: Set((sharing ?? hangout.orderedPeople).map(\.id))
        ), in: hangout)
    }

    // MARK: People

    @Test func meIsCreatedOnce() throws {
        #expect(try people.ensureMe().id == me.id)
        let count = try container.mainContext.fetchCount(FetchDescriptor<Person>(predicate: #Predicate { $0.isMe }))
        #expect(count == 1)
    }

    @Test func namesAreTrimmedAndRequired() throws {
        #expect(try people.add(name: "  Tia ").name == "Tia")
        #expect(throws: ServiceError.emptyName) { try people.add(name: "   ") }
        #expect(throws: ServiceError.emptyName) { try people.rename(ana, to: "") }
    }

    @Test func archivingKeepsHistory() throws {
        let hangout = try hangouts.create(title: "Lunch", date: .now, people: [me, ana])
        try people.archive(ana)
        #expect(ana.isArchived)
        #expect(hangout.orderedPeople.map(\.id) == [me.id, ana.id])
        #expect(throws: ServiceError.cannotArchiveMe) { try people.archive(me) }
        try people.restore(ana)
        #expect(!ana.isArchived)
    }

    // MARK: Hangouts

    @Test func createPutsMeFirstAndDefaultsTheTitle() throws {
        let hangout = try hangouts.create(title: " ", date: .now, people: [ana, me, rafi])
        #expect(hangout.orderedPeople.map(\.id) == [me.id, ana.id, rafi.id])
        #expect(hangout.title.hasPrefix("Hangout"))
        #expect(throws: ServiceError.notEnoughPeople) { try hangouts.create(title: "Solo", date: .now, people: [me]) }
    }

    @Test func equalSplitAndCheckOff() throws {
        let hangout = try hangouts.create(title: "Dinner", date: .now, people: [me, ana, rafi, sam])
        let expense = try dinner(hangout)
        #expect(expense.participantIDs.isEmpty, "everyone is stored as an empty list")

        var result = try hangouts.calculate(hangout).get()
        #expect(result.responsibility[MemberID(ana.id)] == Money(minor: 30_000))
        #expect(result.transfers.count == 3)
        #expect(hangouts.status(for: hangout).paid == 0)
        #expect(hangouts.status(for: hangout).owing == 3)

        let anaPays = try #require(result.transfers.first { $0.from == MemberID(ana.id) })
        try hangouts.checkOff(anaPays, in: hangout)
        result = try hangouts.calculate(hangout).get()
        #expect(result.isSettled(MemberID(ana.id)))
        #expect(result.transfers.count == 2)
        #expect(hangouts.status(for: hangout).paid == 1)

        for transfer in result.transfers { try hangouts.checkOff(transfer, in: hangout) }
        #expect(hangouts.status(for: hangout).isSettled)

        let payment = try #require(hangout.payments?.first { $0.fromID == ana.id })
        try hangouts.undo(payment)
        result = try hangouts.calculate(hangout).get()
        #expect(!result.isSettled(MemberID(ana.id)))
        #expect(!hangouts.status(for: hangout).isSettled)
    }

    /// "Mark paid" pressed twice: the second time it isn't open any more.
    @Test func aPaidTransferIsNotOpen() throws {
        let hangout = try hangouts.create(title: "Dinner", date: .now, people: [me, ana, rafi, sam])
        let expense = try dinner(hangout)
        let transfers = try hangouts.calculate(hangout).get().transfers
        let anaPays = try #require(transfers.first { $0.from == MemberID(ana.id) })
        #expect(transfers.allSatisfy { hangouts.isOpen($0, in: hangout) })
        #expect(!hangouts.isOpen(anaPays, kind: .iou, in: hangout), "it's no IOU")

        let payment = try hangouts.checkOff(anaPays, in: hangout)
        #expect(!hangouts.isOpen(anaPays, in: hangout))
        #expect(transfers.filter { hangouts.isOpen($0, in: hangout) }.count == 2, "the others still are")
        try hangouts.undo(payment)
        #expect(hangouts.isOpen(anaPays, in: hangout))
        // The bill went away, or part was paid: what's on the screen is no longer what's owed.
        try hangouts.record(PaymentDraft(from: ana.id, to: me.id, amount: Money(minor: 100)), in: hangout)
        #expect(!hangouts.isOpen(anaPays, in: hangout))
        try hangouts.delete(expense)
        #expect(transfers.allSatisfy { !hangouts.isOpen($0, in: hangout) })
    }

    @Test func savingHappensOnce() throws {
        struct Problem: Error {}
        var once = Once(), times = 0
        #expect(throws: Problem.self) { try once.run { throw Problem() } }
        #expect(!once.isDone, "it can be tried again")
        once.run { times += 1 }
        once.run { times += 1 }
        #expect(times == 1 && once.isDone)
    }

    @Test func editingAfterPaymentShowsWhatsLeft() throws {
        let hangout = try hangouts.create(title: "Dinner", date: .now, people: [me, ana, rafi, sam])
        let expense = try dinner(hangout)
        let anaPays = try #require(try hangouts.calculate(hangout).get().transfers.first { $0.from == MemberID(ana.id) })
        try hangouts.checkOff(anaPays, in: hangout)

        try hangouts.save(ExpenseDraft(id: expense.id, title: "Dinner", total: Money(minor: 132_000), payerID: me.id,
                                       participantIDs: Set(hangout.memberIDs)), in: hangout)
        let result = try hangouts.calculate(hangout).get()
        #expect(hangout.expenses?.count == 1)
        #expect(result.transfers.contains(Transfer(from: MemberID(ana.id), to: MemberID(me.id), amount: Money(minor: 3_000))))
    }

    @Test func someoneElsePaysAndNotEveryoneShares() throws {
        let hangout = try hangouts.create(title: "Night", date: .now, people: [me, ana, rafi, sam])
        _ = try dinner(hangout)
        _ = try dinner(hangout, total: 30_000, payer: ana, sharing: [me, ana, rafi])

        let result = try hangouts.calculate(hangout).get()
        #expect(result.responsibility[MemberID(sam.id)] == Money(minor: 30_000))
        #expect(result.responsibility[MemberID(rafi.id)] == Money(minor: 40_000))
        #expect(result.net[MemberID(ana.id)] == Money(minor: -10_000))
    }

    @Test func invalidDraftsAreRejected() throws {
        let hangout = try hangouts.create(title: "Dinner", date: .now, people: [me, ana])
        #expect(throws: ServiceError.invalidAmount) {
            try hangouts.save(ExpenseDraft(id: UUID(), title: "", total: .zero, payerID: me.id, participantIDs: [me.id]), in: hangout)
        }
        #expect(throws: ServiceError.noParticipants) {
            try hangouts.save(ExpenseDraft(id: UUID(), title: "", total: Money(minor: 100), payerID: me.id, participantIDs: []), in: hangout)
        }
        #expect(hangout.expenses?.isEmpty == true)
    }

    @Test func latecomersDontJoinEarlierExpenses() throws {
        let hangout = try hangouts.create(title: "Dinner", date: .now, people: [me, ana, rafi])
        let expense = try dinner(hangout, total: 90_000)
        try hangouts.addMembers([sam], to: hangout)

        #expect(hangout.memberIDs == [me.id, ana.id, rafi.id, sam.id])
        #expect(Set(expense.participantIDs) == [me.id, ana.id, rafi.id])
        let result = try hangouts.calculate(hangout).get()
        #expect(result.responsibility[MemberID(sam.id)] == .zero)
        #expect(result.responsibility[MemberID(ana.id)] == Money(minor: 30_000))
    }

    @Test func membersCanOnlyLeaveWhenUnused() throws {
        let hangout = try hangouts.create(title: "Dinner", date: .now, people: [me, ana, rafi, sam])
        #expect(hangouts.canRemove(sam, from: hangout))
        _ = try dinner(hangout, payer: rafi, sharing: [me, ana, rafi])

        #expect(!hangouts.canRemove(rafi, from: hangout))
        #expect(throws: ServiceError.memberInUse(name: "Rafi")) { try hangouts.removeMember(rafi, from: hangout) }
        try hangouts.removeMember(sam, from: hangout)
        #expect(hangout.memberIDs == [me.id, ana.id, rafi.id])
    }

    @Test func deletingAnExpense() throws {
        let hangout = try hangouts.create(title: "Dinner", date: .now, people: [me, ana])
        let expense = try dinner(hangout)
        try hangouts.delete(expense)
        #expect(hangout.expenses?.isEmpty == true)
        #expect(try hangouts.calculate(hangout).get().transfers.isEmpty)
    }

    // MARK: Mapping

    @Test func storedRulesReachTheEngine() throws {
        let hangout = try hangouts.create(title: "Dinner", date: .now, people: [me, ana, rafi, sam])
        let expense = try dinner(hangout)
        let fixed = RuleRecord(kind: .fixed, scope: .expense, memberID: me.id)
        fixed.amountMinor = 60_000
        fixed.expense = expense
        let covered = RuleRecord(kind: .coveredBy, scope: .hangout, memberID: sam.id)
        covered.covererID = rafi.id
        covered.hangout = hangout
        let broken = RuleRecord(kind: .weight, scope: .expense, memberID: ana.id)
        broken.expense = expense
        container.mainContext.insert(fixed)
        container.mainContext.insert(covered)
        container.mainContext.insert(broken)

        let input = SplitInputMapper.input(for: hangout)
        #expect(input.rules == [.coveredBy(MemberID(sam.id), coverer: MemberID(rafi.id), trackIOU: false)])
        #expect(input.expenses.first?.rules == [.fixed(MemberID(me.id), Money(minor: 60_000))], "a weight without a value is skipped")

        let result = try hangouts.calculate(hangout).get()
        #expect(result.responsibility[MemberID(rafi.id)] == Money(minor: 40_000))
        #expect(result.responsibility[MemberID(sam.id)] == .zero)
    }

    @Test func errorsReadAsSentences() throws {
        let hangout = try hangouts.create(title: "Dinner", date: .now, people: [me, ana])
        let text = SplitErrorText.message(for: .notAParticipant(MemberID(ana.id), ExpenseID()), in: hangout)
        #expect(text == "Ana isn't sharing this expense.")
    }
}
