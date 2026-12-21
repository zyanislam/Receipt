import Foundation
import Testing
@testable import SplitKit

/// Small, fast, seeded generator so failures can be replayed.
struct SplitMix64: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Random hangouts with every kind of rule. Not every one is valid; invalid ones must throw, never crash.
struct HangoutGenerator {
    var rng: SplitMix64

    mutating func chance(_ p: Double) -> Bool { Double.random(in: 0..<1, using: &rng) < p }
    mutating func int(_ range: ClosedRange<Int64>) -> Int64 { Int64.random(in: range, using: &rng) }

    mutating func hangout() -> HangoutInput {
        let members = (0..<Int(int(2...7))).map { _ in MemberID(UUID(uuid: uuid())) }
        let unit = [Int64(1), 1, 100, 500, 1000].randomElement(using: &rng)!

        var rules: [Rule] = []
        for (i, member) in members.enumerated() {
            if chance(0.08) { rules.append(.excluded(member)) }
            if chance(0.1) { rules.append(.weight(member, hundredths: Int(int(0...300)))) }
            if i > 0 && chance(0.12) {
                // Cover by someone earlier, so the hangout-level graph has no cycles.
                rules.append(.coveredBy(member, coverer: members[Int(int(0...Int64(i - 1)))], trackIOU: chance(0.5)))
            }
            if chance(0.08) { rules.append(.fixedForHangout(member, Money(minor: int(0...300_000)))) }
        }

        var expenses: [ExpenseInput] = []
        for _ in 0..<int(0...5) {
            let total = Money(minor: chance(0.1) ? 0 : int(1...1_000_000))
            var participants: Set<MemberID> = []
            if chance(0.4) {
                participants = Set(members.filter { _ in chance(0.6) })
            }
            let sharing = participants.isEmpty ? members : members.filter(participants.contains)
            var expenseRules: [Rule] = []
            for (i, member) in sharing.enumerated() {
                switch int(0...9) {
                case 0: expenseRules.append(.excluded(member))
                case 1: expenseRules.append(.fixed(member, Money(minor: int(0...total.minor / Int64(sharing.count * 2 + 1)))))
                case 2: expenseRules.append(.weight(member, hundredths: Int(int(50...300))))
                default: break
                }
                if chance(0.15) {
                    expenseRules.append(.extra(member, title: "item", Money(minor: int(0...total.minor / Int64(sharing.count * 3 + 1)))))
                }
                if i > 0 && chance(0.1) {
                    expenseRules.append(.coveredBy(member, coverer: sharing[Int(int(0...Int64(i - 1)))], trackIOU: chance(0.5)))
                }
            }
            expenses.append(ExpenseInput(
                total: total,
                payer: members.randomElement(using: &rng)!,
                participants: participants,
                rules: expenseRules
            ))
        }

        var payments: [PaymentInput] = []
        for _ in 0..<int(0...3) {
            let from = members.randomElement(using: &rng)!
            let to = members.randomElement(using: &rng)!
            payments.append(PaymentInput(from: from, to: to, amount: Money(minor: int(1...200_000)), kind: chance(0.8) ? .settlement : .iou))
        }

        return HangoutInput(members: members, roundingUnit: unit, rules: rules, expenses: expenses, payments: payments)
    }

    private mutating func uuid() -> uuid_t {
        let a = rng.next(), b = rng.next()
        return withUnsafeBytes(of: (a, b)) { raw in raw.load(as: uuid_t.self) }
    }
}

@Suite("Properties")
struct PropertyTests {
    @Test("Invariants hold for random hangouts", arguments: [SettlementStyle.simplified, .direct])
    func invariants(style: SettlementStyle) {
        var generator = HangoutGenerator(rng: SplitMix64(seed: 2026))
        var valid = 0
        for iteration in 0..<3000 {
            let input = generator.hangout()
            guard let result = try? SplitEngine.calculate(input, style: style) else { continue }
            valid += 1
            if let broken = brokenInvariant(input, result, style: style) {
                Issue.record("iteration \(iteration): \(broken)")
                return
            }
        }
        // Enough of the random cases must be valid for the test to mean something.
        #expect(valid > 1500)
    }

    @Test("Same input, same output")
    func deterministic() throws {
        var generator = HangoutGenerator(rng: SplitMix64(seed: 7))
        var checked = 0
        for _ in 0..<500 {
            let input = generator.hangout()
            guard let first = try? SplitEngine.calculate(input) else { continue }
            // Rebuild the participant sets so their internal order can differ.
            var copy = input
            copy.expenses = input.expenses.map { expense in
                var expense = expense
                expense.participants = Set(expense.participants.shuffled())
                return expense
            }
            #expect(try SplitEngine.calculate(copy) == first)
            checked += 1
        }
        #expect(checked > 250)
    }

    @Test("Weighted split adds up and is fair to the unit")
    func weightedSplit() {
        var rng = SplitMix64(seed: 99)
        for _ in 0..<5000 {
            let count = Int.random(in: 1...8, using: &rng)
            let pool = (0..<count).map { _ in (member: MemberID(), weight: Int64.random(in: 0...400, using: &rng)) }
            guard pool.contains(where: { $0.weight > 0 }) else { continue }
            let amount = Int64.random(in: -2_000_000...2_000_000, using: &rng)
            let unit = [Int64(1), 100, 500, 1000].randomElement(using: &rng)!
            let payer = Bool.random(using: &rng) ? pool.randomElement(using: &rng)!.member : nil

            let parts = WeightedSplit.split(amount, pool: pool, unit: unit, payer: payer)
            #expect(parts.values.reduce(0) { $0 + $1.total } == amount)

            let totalWeight = Double(pool.reduce(0) { $0 + $1.weight })
            for (member, weight) in pool {
                let part = parts[member]!
                #expect(part.base % unit == 0)
                if weight == 0 { #expect(part.total == 0) }
                // Everyone is within one unit of their exact share, plus the sub-unit residue.
                let exact = Double(amount) * Double(weight) / totalWeight
                #expect(abs(Double(part.total) - exact) <= Double(unit) + Double(unit - 1) + 1e-6)
            }
        }
    }

    @Test("Equal weights without rounding differ by at most one minor unit")
    func equalFairness() {
        var rng = SplitMix64(seed: 5)
        for _ in 0..<2000 {
            let pool = (0..<Int.random(in: 1...9, using: &rng)).map { _ in (member: MemberID(), weight: Int64(100)) }
            let amount = Int64.random(in: 0...5_000_000, using: &rng)
            let totals = WeightedSplit.split(amount, pool: pool, unit: 1, payer: pool[0].member).values.map(\.total)
            #expect(totals.max()! - totals.min()! <= 1)
        }
    }
}
