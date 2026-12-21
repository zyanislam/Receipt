import Testing
@testable import SplitKit

/// docs/SPLIT_RULES.md §9, one test per example. Me paid unless stated.
@Suite("Worked examples")
struct WorkedExamplesTests {
    typealias C = Cast

    private func calculate(_ input: HangoutInput, style: SettlementStyle = .simplified) throws -> HangoutResult {
        let result = try SplitEngine.calculate(input, style: style)
        #expect(brokenInvariant(input, result, style: style) == nil)
        return result
    }

    @Test("E1 — Equal")
    func e1() throws {
        let dinner = ExpenseInput(total: amt(1200), payer: C.me)
        let result = try calculate(HangoutInput(members: C.four, expenses: [dinner]))

        for member in C.four { #expect(result.share(member, of: dinner.id) == amt(300)) }
        #expect(result.transfers == [
            Transfer(from: C.ana, to: C.me, amount: amt(300)),
            Transfer(from: C.rafi, to: C.me, amount: amt(300)),
            Transfer(from: C.sam, to: C.me, amount: amt(300)),
        ])
        #expect(result.explanations[C.ana] == [
            ExplanationLine(expense: dinner.id, kind: .equalShare(among: 4), amount: amt(300)),
        ])
    }

    @Test("E2 — I'll give more")
    func e2() throws {
        let dinner = ExpenseInput(total: amt(1200), payer: C.me, rules: [.fixed(C.me, amt(600))])
        let result = try calculate(HangoutInput(members: C.four, expenses: [dinner]))

        #expect(result.owes(C.me) == amt(600))
        for member in [C.ana, C.rafi, C.sam] { #expect(result.owes(member) == amt(200)) }
        #expect(result.explanations[C.me] == [ExplanationLine(expense: dinner.id, kind: .fixed, amount: amt(600))])
        #expect(result.explanations[C.ana]?.first?.kind == .equalShare(among: 3))
    }

    @Test("E3 — In the group but not sharing")
    func e3() throws {
        let dinner = ExpenseInput(total: amt(1200), payer: C.me, rules: [.excluded(C.sam)])
        let result = try calculate(HangoutInput(members: C.four, expenses: [dinner]))

        for member in [C.me, C.ana, C.rafi] { #expect(result.owes(member) == amt(400)) }
        #expect(result.owes(C.sam) == .zero)
        #expect(result.isSettled(C.sam))
    }

    @Test("E3 — Not sharing all night (hangout scope)")
    func e3HangoutScope() throws {
        let dinner = ExpenseInput(total: amt(1200), payer: C.me)
        let cab = ExpenseInput(total: amt(300), payer: C.me)
        let result = try calculate(HangoutInput(members: C.four, rules: [.excluded(C.sam)], expenses: [dinner, cab]))

        #expect(result.owes(C.sam) == .zero)
        #expect(result.owes(C.ana) == amt(500))
    }

    @Test("E3 — Expense rule wins over hangout rule")
    func e3ExpenseOverridesHangout() throws {
        // Sam isn't sharing tonight, but agreed to put 100 towards the cab.
        let dinner = ExpenseInput(total: amt(1200), payer: C.me)
        let cab = ExpenseInput(total: amt(400), payer: C.me, rules: [.fixed(C.sam, amt(100))])
        let result = try calculate(HangoutInput(members: C.four, rules: [.excluded(C.sam)], expenses: [dinner, cab]))

        #expect(result.share(C.sam, of: dinner.id) == .zero)
        #expect(result.share(C.sam, of: cab.id) == amt(100))
        #expect(result.share(C.ana, of: cab.id) == amt(100))
    }

    @Test("E4 — Different amount")
    func e4() throws {
        let dinner = ExpenseInput(total: amt(1200), payer: C.me, rules: [.fixed(C.ana, amt(150))])
        let result = try calculate(HangoutInput(members: C.four, expenses: [dinner]))

        #expect(result.owes(C.ana) == amt(150))
        for member in [C.me, C.rafi, C.sam] { #expect(result.owes(member) == amt(350)) }
    }

    @Test("E5 — Someone pays for someone")
    func e5() throws {
        let dinner = ExpenseInput(
            total: amt(1200), payer: C.me,
            rules: [.coveredBy(C.sam, coverer: C.rafi, trackIOU: true)]
        )
        let result = try calculate(HangoutInput(members: C.four, expenses: [dinner]))

        #expect(result.share(C.sam, of: dinner.id) == amt(300))
        #expect(result.owes(C.rafi) == amt(600))
        #expect(result.owes(C.sam) == .zero)
        #expect(result.explanations[C.rafi] == [
            ExplanationLine(expense: dinner.id, kind: .equalShare(among: 4), amount: amt(300)),
            ExplanationLine(expense: dinner.id, kind: .covering(C.sam), amount: amt(300)),
        ])
        #expect(result.explanations[C.sam]?.last == ExplanationLine(expense: dinner.id, kind: .coveredBy(C.rafi), amount: -amt(300)))
        #expect(result.transfers == [
            Transfer(from: C.rafi, to: C.me, amount: amt(600)),
            Transfer(from: C.ana, to: C.me, amount: amt(300)),
        ])
        #expect(result.ious == [Transfer(from: C.sam, to: C.rafi, amount: amt(300))])
    }

    @Test("E5 — IOU checked off")
    func e5IOUPaid() throws {
        let dinner = ExpenseInput(
            total: amt(1200), payer: C.me,
            rules: [.coveredBy(C.sam, coverer: C.rafi, trackIOU: true)]
        )
        let paid = PaymentInput(from: C.sam, to: C.rafi, amount: amt(300), kind: .iou)
        let result = try calculate(HangoutInput(members: C.four, expenses: [dinner], payments: [paid]))

        #expect(result.ious.isEmpty)
        // IOU payments don't touch the hangout settlement.
        #expect(result.net[C.rafi] == -amt(600))
    }

    @Test("E6 — Everything at once")
    func e6() throws {
        let dinner = ExpenseInput(total: amt(2000), payer: C.me, rules: [
            .fixed(C.me, amt(600)),
            .excluded(C.tia),
            .extra(C.ana, title: "Cocktail", amt(200)),
            .coveredBy(C.sam, coverer: C.rafi, trackIOU: false),
        ])
        let result = try calculate(HangoutInput(members: C.five, expenses: [dinner]))

        #expect(result.share(C.me, of: dinner.id) == amt(600))
        #expect(result.share(C.ana, of: dinner.id) == amt(600))
        #expect(result.share(C.rafi, of: dinner.id) == amt(400))
        #expect(result.share(C.sam, of: dinner.id) == amt(400))
        #expect(result.share(C.tia, of: dinner.id) == .zero)
        #expect(result.owes(C.rafi) == amt(800))
        #expect(result.explanations[C.ana] == [
            ExplanationLine(expense: dinner.id, kind: .extra(title: "Cocktail"), amount: amt(200)),
            ExplanationLine(expense: dinner.id, kind: .equalShare(among: 3), amount: amt(400)),
        ])
        #expect(result.transfers == [
            Transfer(from: C.rafi, to: C.me, amount: amt(800)),
            Transfer(from: C.ana, to: C.me, amount: amt(600)),
        ])
        #expect(result.ious.isEmpty)
    }

    @Test("E7 — Weights")
    func e7() throws {
        let pizza = ExpenseInput(
            total: amt(1000), payer: C.me, participants: [C.me, C.ana, C.rafi],
            rules: [.weight(C.rafi, hundredths: 200)]
        )
        let result = try calculate(HangoutInput(members: C.four, expenses: [pizza]))

        #expect(result.owes(C.me) == amt(250))
        #expect(result.owes(C.ana) == amt(250))
        #expect(result.owes(C.rafi) == amt(500))
        #expect(result.owes(C.sam) == .zero)
        #expect(result.explanations[C.rafi] == [
            ExplanationLine(expense: pizza.id, kind: .weightedShare(hundredths: 200), amount: amt(500)),
        ])
    }

    @Test("E8 — Rounding to the cent, payer takes the leftover")
    func e8Cents() throws {
        let bill = ExpenseInput(total: amt(1000), payer: C.me)
        let result = try calculate(HangoutInput(members: [C.me, C.ana, C.rafi], expenses: [bill]))

        #expect(result.owes(C.me) == Money(minor: 33334))
        #expect(result.owes(C.ana) == Money(minor: 33333))
        #expect(result.owes(C.rafi) == Money(minor: 33333))
        #expect(result.explanations[C.me]?.last == ExplanationLine(expense: bill.id, kind: .rounding, amount: Money(minor: 1)))
    }

    @Test("E8 — Leftover goes to the payer, whoever that is")
    func e8OtherPayer() throws {
        let bill = ExpenseInput(total: amt(1000), payer: C.rafi)
        let result = try calculate(HangoutInput(members: [C.me, C.ana, C.rafi], expenses: [bill]))

        #expect(result.owes(C.rafi) == Money(minor: 33334))
        #expect(result.owes(C.me) == Money(minor: 33333))
    }

    @Test("E8 — Rounding to tens", arguments: [
        (Int64(1000), Int64(340), Int64(330)),
        (Int64(1005), Int64(345), Int64(330)),
    ])
    func e8Tens(total: Int64, payerShare: Int64, otherShare: Int64) throws {
        let bill = ExpenseInput(total: amt(total), payer: C.me)
        let input = HangoutInput(members: [C.me, C.ana, C.rafi], roundingUnit: 1000, expenses: [bill])
        let result = try calculate(input)

        #expect(result.owes(C.me) == amt(payerShare))
        #expect(result.owes(C.ana) == amt(otherShare))
        #expect(result.owes(C.rafi) == amt(otherShare))
    }

    @Test("E9 — Fixed for the whole night", arguments: [
        (Int64(250), Int64(450)),
        (Int64(700), Int64(300)),
    ])
    func e9(anaTotal: Int64, othersTotal: Int64) throws {
        let dinner = ExpenseInput(total: amt(1200), payer: C.me)
        let cab = ExpenseInput(total: amt(400), payer: C.me)
        let input = HangoutInput(
            members: C.four,
            rules: [.fixedForHangout(C.ana, amt(anaTotal))],
            expenses: [dinner, cab]
        )
        let result = try calculate(input)

        #expect(result.owes(C.ana) == amt(anaTotal))
        for member in [C.me, C.rafi, C.sam] { #expect(result.owes(member) == amt(othersTotal)) }
        #expect(result.explanations[C.ana]?.last == ExplanationLine(
            expense: nil, kind: .hangoutAdjustment(for: C.ana), amount: amt(anaTotal - 400)
        ))
        #expect(result.explanations[C.rafi]?.last == ExplanationLine(
            expense: nil, kind: .hangoutAdjustment(for: C.ana), amount: amt(othersTotal - 400)
        ))
    }

    @Test("E10 — Two payers, simplified")
    func e10() throws {
        let dinner = ExpenseInput(total: amt(1200), payer: C.me)
        let cab = ExpenseInput(total: amt(400), payer: C.ana)
        let result = try calculate(HangoutInput(members: C.four, expenses: [dinner, cab]))

        #expect(result.net == [C.me: amt(800), C.ana: .zero, C.rafi: -amt(400), C.sam: -amt(400)])
        #expect(result.transfers == [
            Transfer(from: C.rafi, to: C.me, amount: amt(400)),
            Transfer(from: C.sam, to: C.me, amount: amt(400)),
        ])
        #expect(result.isSettled(C.ana))
    }

    @Test("E10 — Two payers, direct")
    func e10Direct() throws {
        let dinner = ExpenseInput(total: amt(1200), payer: C.me)
        let cab = ExpenseInput(total: amt(400), payer: C.ana)
        let result = try calculate(HangoutInput(members: C.four, expenses: [dinner, cab]), style: .direct)

        #expect(result.transfers == [
            Transfer(from: C.ana, to: C.me, amount: amt(200)),
            Transfer(from: C.rafi, to: C.me, amount: amt(300)),
            Transfer(from: C.rafi, to: C.ana, amount: amt(100)),
            Transfer(from: C.sam, to: C.me, amount: amt(300)),
            Transfer(from: C.sam, to: C.ana, amount: amt(100)),
        ])
    }

    @Test("E11 — Edit after someone paid")
    func e11() throws {
        let dinner = ExpenseInput(total: amt(1320), payer: C.me)
        let cab = ExpenseInput(total: amt(400), payer: C.ana)
        let rafiPaid = PaymentInput(from: C.rafi, to: C.me, amount: amt(400))
        let result = try calculate(HangoutInput(members: C.four, expenses: [dinner, cab], payments: [rafiPaid]))

        #expect(result.net[C.me] == amt(490))
        #expect(result.net[C.rafi] == -amt(30))
        #expect(result.transfers == [
            Transfer(from: C.sam, to: C.me, amount: amt(430)),
            Transfer(from: C.ana, to: C.me, amount: amt(30)),
            Transfer(from: C.rafi, to: C.me, amount: amt(30)),
        ])
        #expect(!result.isSettled)
    }

    @Test("E11 — Overpaid shows as owed back")
    func e11Overpaid() throws {
        let dinner = ExpenseInput(total: amt(1200), payer: C.me)
        let anaPaid = PaymentInput(from: C.ana, to: C.me, amount: amt(320))
        let result = try calculate(HangoutInput(members: C.four, expenses: [dinner], payments: [anaPaid]))

        #expect(result.net[C.ana] == amt(20))
        #expect(result.transfers.contains(Transfer(from: C.me, to: C.ana, amount: amt(20))) == false)
        #expect(result.transfers.map(\.amount).sum() == amt(600))
    }

    @Test("E11 — Everyone paid, hangout settled")
    func e11Settled() throws {
        let dinner = ExpenseInput(total: amt(1200), payer: C.me)
        let payments = [C.ana, C.rafi, C.sam].map { PaymentInput(from: $0, to: C.me, amount: amt(300)) }
        let result = try calculate(HangoutInput(members: C.four, expenses: [dinner], payments: payments))

        #expect(result.isSettled)
        #expect(C.four.allSatisfy(result.isSettled))
    }

    @Test("E12 — Coverage chain")
    func e12Chain() throws {
        let dinner = ExpenseInput(total: amt(1200), payer: C.me)
        let input = HangoutInput(members: C.four, rules: [
            .coveredBy(C.sam, coverer: C.rafi, trackIOU: true),
            .coveredBy(C.rafi, coverer: C.ana, trackIOU: true),
        ], expenses: [dinner])
        let result = try calculate(input)

        #expect(result.owes(C.ana) == amt(900))
        #expect(result.owes(C.rafi) == .zero)
        #expect(result.owes(C.sam) == .zero)
        #expect(result.explanations[C.sam]?.last?.kind == .coveredBy(C.ana))
        #expect(result.ious == [
            Transfer(from: C.rafi, to: C.ana, amount: amt(600)),
            Transfer(from: C.sam, to: C.rafi, amount: amt(300)),
        ])
    }

    @Test("E12 — Coverage cycle")
    func e12Cycle() {
        let dinner = ExpenseInput(total: amt(1200), payer: C.me)
        let input = HangoutInput(members: C.four, rules: [
            .coveredBy(C.ana, coverer: C.rafi, trackIOU: false),
            .coveredBy(C.rafi, coverer: C.ana, trackIOU: false),
        ], expenses: [dinner])

        #expect(throws: SplitError.coverageCycle(C.ana)) { try SplitEngine.calculate(input) }
    }

    @Test("E13 — Over-allocated")
    func e13Over() {
        let dinner = ExpenseInput(total: amt(1000), payer: C.me, rules: [.fixed(C.ana, amt(600)), .fixed(C.rafi, amt(500))])
        #expect(throws: SplitError.overAllocated(dinner.id, by: amt(100))) {
            try SplitEngine.calculate(HangoutInput(members: C.four, expenses: [dinner]))
        }
    }

    @Test("E13 — Nothing left to split")
    func e13NothingLeft() {
        let dinner = ExpenseInput(
            total: amt(1000), payer: C.me, participants: [C.me, C.ana],
            rules: [.fixed(C.me, amt(400)), .fixed(C.ana, amt(400))]
        )
        #expect(throws: SplitError.nothingLeftToSplit(dinner.id, amount: amt(200))) {
            try SplitEngine.calculate(HangoutInput(members: C.four, expenses: [dinner]))
        }
    }
}
