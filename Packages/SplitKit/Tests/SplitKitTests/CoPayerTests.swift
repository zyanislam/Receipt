import Testing
@testable import SplitKit

/// docs/SPLIT_RULES.md §6 and E15.
@Suite("Several payers")
struct CoPayerTests {
    private typealias C = Cast

    private func calculate(_ expenses: [ExpenseInput], style: SettlementStyle = .simplified, members: [MemberID] = Cast.four) throws -> HangoutResult {
        let input = HangoutInput(members: members, expenses: expenses)
        let result = try SplitEngine.calculate(input, style: style)
        #expect(brokenInvariant(input, result, style: style) == nil)
        return result
    }

    @Test("E15 — Two people put in", arguments: [SettlementStyle.simplified, .direct])
    func twoPayers(style: SettlementStyle) throws {
        let dinner = ExpenseInput(total: amt(1200), payer: C.me, coPayers: [C.ana: amt(500)])
        let result = try calculate([dinner], style: style)
        #expect(result.paid[C.me] == amt(700))
        #expect(result.paid[C.ana] == amt(500))
        #expect(result.net == [C.me: amt(400), C.ana: amt(200), C.rafi: amt(-300), C.sam: amt(-300)])
        switch style {
        case .simplified:
            #expect(result.transfers == [Transfer(from: C.rafi, to: C.me, amount: amt(300)), Transfer(from: C.sam, to: C.ana, amount: amt(200)),
                                         Transfer(from: C.sam, to: C.me, amount: amt(100))])
        case .direct:
            #expect(result.transfers == [C.rafi, C.sam].flatMap {
                [Transfer(from: $0, to: C.me, amount: amt(200)), Transfer(from: $0, to: C.ana, amount: amt(100))]
            })
        }
    }

    @Test func aPayerWhoPutInTooLittleStillOwes() throws {
        let dinner = ExpenseInput(total: amt(1200), payer: C.me, coPayers: [C.ana: amt(100)])
        let result = try calculate([dinner], style: .direct)
        #expect(result.transfers.contains(Transfer(from: C.ana, to: C.me, amount: amt(200))))
    }

    @Test func oneOtherCanPayItAll() throws {
        let together = try calculate([ExpenseInput(total: amt(1200), payer: C.me, coPayers: [C.ana: amt(1200)])], style: .direct)
        let alone = try calculate([ExpenseInput(total: amt(1200), payer: C.ana)], style: .direct)
        #expect(together.transfers == alone.transfers)
    }

    @Test func badContributions() {
        func error(_ coPayers: [MemberID: Money]) -> SplitError? {
            let bill = ExpenseInput(id: ExpenseID(C.me.rawValue), total: amt(100), payer: C.me, coPayers: coPayers)
            do throws(SplitError) { _ = try SplitEngine.calculate(HangoutInput(members: C.four, expenses: [bill])); return nil } catch { return error }
        }
        let id = ExpenseID(C.me.rawValue)
        #expect(error([C.ana: amt(60), C.rafi: amt(50)]) == .paidTooMuch(id, by: amt(10)))
        #expect(error([C.ana: amt(-1)]) == .negativeAmount(id))
        #expect(error([C.tia: amt(1)]) == .payerNotMember(id))
        #expect(error([C.me: amt(1)]) == .payerNotMember(id))
        #expect(error([C.ana: amt(60), C.rafi: amt(40)]) == nil)
    }

    @Test(arguments: 0..<400) func alwaysSettles(seed: Int) throws {
        var rng = SplitMix64(seed: UInt64(seed))
        let members = Array(C.five.prefix(Int.random(in: 2...5, using: &rng)))
        let expenses = (0..<Int.random(in: 1...4, using: &rng)).map { _ -> ExpenseInput in
            let total = Int64.random(in: 1...100_000, using: &rng), payer = members.randomElement(using: &rng)!
            var left = total, coPayers: [MemberID: Money] = [:]
            for member in members where member != payer && Bool.random(using: &rng) {
                let part = Int64.random(in: 0...left, using: &rng)
                coPayers[member] = Money(minor: part)
                left -= part
            }
            return ExpenseInput(total: Money(minor: total), payer: payer, coPayers: coPayers,
                                participants: Set(members.filter { _ in Bool.random(using: &rng) }))
        }
        for style in [SettlementStyle.simplified, .direct] { _ = try calculate(expenses, style: style, members: members) }
    }
}
