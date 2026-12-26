import Foundation
import SplitKit
import SwiftData
import Testing
@testable import Receipt

/// "Who's paying?": luck, or whoever is furthest behind.
@MainActor
@Suite("Who's paying")
struct WhoPaysTests {
    let container: ModelContainer
    let hangouts: HangoutService
    let me: Person, ana: Person, rafi: Person, sam: Person
    let night: Hangout

    init() throws {
        container = try AppEnvironment.makeModelContainer(inMemory: true)
        let people = PeopleService(context: container.mainContext)
        hangouts = HangoutService(context: container.mainContext)
        me = try people.ensureMe()
        ana = try people.add(name: "Ana")
        rafi = try people.add(name: "Rafi")
        sam = try people.add(name: "Sam")
        night = try hangouts.create(title: "Night", date: .now, people: [me, ana, rafi, sam], currencyCode: "USD")
    }

    /// The same "luck" every time.
    private struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    private func model() -> WhoPaysModel { WhoPaysModel(hangout: night, service: hangouts) }

    private func pay(_ total: Int64, by payer: Person, for people: [Person]) throws {
        try hangouts.save(ExpenseDraft(id: UUID(), title: "Bill", total: Money(minor: total), payerID: payer.id,
                                       participantIDs: Set(people.map(\.id))), in: night)
    }

    /// How often each was picked.
    private func picks(_ model: WhoPaysModel, times: Int = 400) throws -> [String: Int] {
        var luck = Seeded(state: 7), count: [String: Int] = [:]
        for _ in 0..<times { count[try #require(model.choose(using: &luck)).winner.displayName, default: 0] += 1 }
        return count
    }

    @Test func luckGivesEveryoneTheSameChance() throws {
        let count = try picks(model(), times: 4_000)
        #expect(Set(count.keys) == ["You", "Ana", "Rafi", "Sam"])
        #expect(count.values.allSatisfy { (850...1_150).contains($0) }, "a thousand each, give or take: \(count)")
    }

    @Test func luckIgnoresWhatPeopleOwe() throws {
        try pay(9_000, by: me, for: [ana])
        #expect(Set(try picks(model()).keys).count == 4)
    }

    @Test func whoeverOwesTheMostIsNext() throws {
        try pay(6_000, by: me, for: [me, ana, rafi])
        try pay(1_000, by: me, for: [rafi])
        let model = model()
        model.way = .turn
        #expect(try picks(model) == ["Rafi": 400])
        #expect(!model.canPickAgain, "it would be Rafi again")
    }

    @Test func itCanBeYou() async throws {
        try pay(4_000, by: ana, for: [me, ana])
        let model = model()
        model.way = .turn
        await model.pick(pace: .zero)
        #expect(model.picked?.isMe == true && model.spoken == "You pay this one")
        #expect(model.note == "You owe the most: \(night.formatter.string(Money(minor: 2_000))).")
    }

    @Test func whenTwoOweTheSameLuckPicksBetweenThem() async throws {
        try pay(6_000, by: me, for: [me, ana, rafi])
        let model = model()
        model.way = .turn
        #expect(Set(try picks(model).keys) == ["Ana", "Rafi"] && model.canPickAgain)
        await model.pick(pace: .zero)
        let each = night.formatter.string(Money(minor: 2_000))
        #expect(model.note.hasSuffix(" owe the most, \(each) each, so luck decided.") && model.note.contains("Ana") && model.note.contains("Rafi"),
                "it doesn't say one owes more than the other")
    }

    @Test func aPaymentCounts() throws {
        try pay(6_000, by: me, for: [me, ana, rafi])
        try hangouts.settle(ana.id, in: night)
        let model = model()
        model.way = .turn
        #expect(try picks(model) == ["Rafi": 400])
    }

    @Test func whenNobodyOwesAnythingItIsLuck() throws {
        let model = model()
        model.way = .turn
        #expect(Set(try picks(model).keys).count == 4 && model.canPickAgain)
        #expect(model.note.contains("luck"))
    }

    @Test func whoeverSitsOutIsNeverPicked() throws {
        try pay(9_000, by: me, for: [ana, rafi])
        try pay(1_000, by: me, for: [ana])
        let model = model()
        model.toggle(ana)
        #expect(Set(try picks(model).keys) == ["You", "Rafi", "Sam"])
        model.way = .turn
        #expect(try picks(model) == ["Rafi": 400], "the next one behind")
        model.toggle(ana)
        #expect(try picks(model) == ["Ana": 400], "back in")
    }

    @Test func atLeastTwoStayIn() {
        let model = model()
        model.toggle(ana); model.toggle(rafi)
        #expect(!model.canToggle(sam) && !model.canToggle(me) && model.canToggle(ana))
        model.toggle(sam)
        #expect(model.playing.map(\.displayName) == ["You", "Sam"])
    }

    @Test func theRingGoesRoundTheTableAndEndsAtTheWinner() throws {
        let model = model()
        model.toggle(rafi)
        var luck = Seeded(state: 3)
        for _ in 0..<50 {
            let choice = try #require(model.choose(using: &luck)), seats = model.playing.map(\.id)
            #expect(choice.stops.count >= 14 && choice.stops.last == choice.winner.id)
            #expect(!choice.stops.contains(rafi.id))
            for (a, b) in zip(choice.stops, choice.stops.dropFirst()) {
                #expect(seats.firstIndex(of: b) == (seats.firstIndex(of: a)! + 1) % seats.count, "one seat at a time")
            }
        }
    }

    @Test func changingYourMindStartsOver() async {
        let model = model()
        await model.pick(pace: .microseconds(1))
        #expect(model.picked != nil && model.ringAt == model.picked?.id && !model.isPicking)
        model.way = .turn
        #expect(model.picked == nil && model.ringAt == nil && model.spoken == nil)
        await model.pick(pace: .zero)
        model.toggle(ana)
        #expect(model.picked == nil)
    }

    @Test func closingThePageStopsIt() async {
        let model = model()
        let task = Task { await model.pick(pace: .seconds(5)) }
        while !model.isPicking { await Task.yield() }
        #expect(!model.canToggle(ana), "nobody leaves while it's going round")
        task.cancel()
        await task.value
        #expect(model.picked == nil && !model.isPicking)
    }

    @Test func theNewBillStartsWithThem() throws {
        let editor = ExpenseEditorModel(hangout: night, expense: nil, service: hangouts, payer: rafi.id)
        #expect(editor.payerID == rafi.id)
        editor.title = "Dinner"; editor.amountText = "40"
        try editor.save()
        let bill = try #require(night.orderedExpenses.first)
        #expect(bill.payerID == rafi.id && bill.totalMinor == 4_000)
        #expect(try hangouts.calculate(night).get().net[MemberID(rafi.id)] == Money(minor: 3_000))
        // Nobody picked, or someone who has left since: you, as always.
        #expect(ExpenseEditorModel(hangout: night, expense: nil, service: hangouts).payerID == me.id)
        #expect(ExpenseEditorModel(hangout: night, expense: nil, service: hangouts, payer: UUID()).payerID == me.id)
    }
}
