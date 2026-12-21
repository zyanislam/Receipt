import Testing
@testable import SplitKit

@Suite("Validation")
struct ValidationTests {
    typealias C = Cast
    let stranger = MemberID()

    private func error(_ input: HangoutInput) -> SplitError? {
        do {
            _ = try SplitEngine.calculate(input)
            return nil
        } catch {
            return error
        }
    }

    private func expense(_ rules: [Rule], total: Money = amt(1000), participants: Set<MemberID> = []) -> ExpenseInput {
        ExpenseInput(id: ExpenseID(Cast.me.rawValue), total: total, payer: Cast.me, participants: participants, rules: rules)
    }

    private var expenseID: ExpenseID { ExpenseID(C.me.rawValue) }

    @Test func fixedWithExtraConflicts() {
        let input = HangoutInput(members: C.four, expenses: [expense([.fixed(C.ana, amt(100)), .extra(C.ana, title: "Tea", amt(20))])])
        #expect(error(input) == .conflictingRules(C.ana, expenseID))
    }

    @Test func fixedWithWeightConflicts() {
        let input = HangoutInput(members: C.four, expenses: [expense([.weight(C.ana, hundredths: 200), .fixed(C.ana, amt(100))])])
        #expect(error(input) == .conflictingRules(C.ana, expenseID))
    }

    @Test func excludedWithFixedConflicts() {
        let input = HangoutInput(members: C.four, expenses: [expense([.excluded(C.ana), .fixed(C.ana, amt(100))])])
        #expect(error(input) == .conflictingRules(C.ana, expenseID))
    }

    @Test func fixedForHangoutAndExcludedConflict() {
        let input = HangoutInput(members: C.four, rules: [.excluded(C.ana), .fixedForHangout(C.ana, amt(100))])
        #expect(error(input) == .conflictingRules(C.ana, nil))
    }

    @Test func duplicateRule() {
        let input = HangoutInput(members: C.four, expenses: [expense([.fixed(C.ana, amt(100)), .fixed(C.ana, amt(200))])])
        #expect(error(input) == .duplicateRule(C.ana, expenseID))
    }

    @Test func extrasCanRepeat() throws {
        let input = HangoutInput(members: C.four, expenses: [expense([
            .extra(C.ana, title: "Tea", amt(20)), .extra(C.ana, title: "Cake", amt(80)),
        ])])
        let result = try SplitEngine.calculate(input)
        #expect(result.owes(C.ana) == amt(325))
    }

    @Test func scopes() {
        #expect(error(HangoutInput(members: C.four, rules: [.fixed(C.ana, amt(1))])) == .invalidScope(C.ana, nil))
        #expect(error(HangoutInput(members: C.four, rules: [.extra(C.ana, title: "x", amt(1))])) == .invalidScope(C.ana, nil))
        let input = HangoutInput(members: C.four, expenses: [expense([.fixedForHangout(C.ana, amt(1))])])
        #expect(error(input) == .invalidScope(C.ana, expenseID))
    }

    @Test func fixedForSomeoneNotSharing() {
        let input = HangoutInput(members: C.four, expenses: [expense([.fixed(C.sam, amt(100))], participants: [C.me, C.ana])])
        #expect(error(input) == .notAParticipant(C.sam, expenseID))
    }

    @Test func unknownMembers() {
        #expect(error(HangoutInput(members: C.four, rules: [.excluded(stranger)])) == .unknownMember(stranger))
        #expect(error(HangoutInput(members: C.four, rules: [.coveredBy(C.ana, coverer: stranger, trackIOU: false)])) == .unknownMember(stranger))
        #expect(error(HangoutInput(members: C.four, expenses: [expense([], participants: [stranger])])) == .unknownMember(stranger))
        let payment = PaymentInput(from: stranger, to: C.me, amount: amt(1))
        #expect(error(HangoutInput(members: C.four, payments: [payment])) == .unknownMember(stranger))
    }

    @Test func payerMustBeMember() {
        let bill = ExpenseInput(total: amt(10), payer: stranger)
        #expect(error(HangoutInput(members: C.four, expenses: [bill])) == .payerNotMember(bill.id))
    }

    @Test func duplicateMember() {
        #expect(error(HangoutInput(members: [C.me, C.ana, C.me])) == .duplicateMember(C.me))
    }

    @Test func negativeAmounts() {
        #expect(error(HangoutInput(members: C.four, expenses: [expense([], total: -amt(1))])) == .negativeAmount(expenseID))
        #expect(error(HangoutInput(members: C.four, expenses: [expense([.fixed(C.ana, -amt(1))])])) == .negativeAmount(expenseID))
        #expect(error(HangoutInput(members: C.four, payments: [PaymentInput(from: C.ana, to: C.me, amount: .zero)])) == .negativeAmount(nil))
    }

    @Test func weights() {
        #expect(error(HangoutInput(members: C.four, rules: [.weight(C.ana, hundredths: -1)])) == .invalidWeight(C.ana))
    }

    @Test func selfCoverageIsACycle() {
        #expect(error(HangoutInput(members: C.four, rules: [.coveredBy(C.ana, coverer: C.ana, trackIOU: false)])) == .coverageCycle(C.ana))
    }

    @Test func roundingUnit() {
        #expect(error(HangoutInput(members: C.four, roundingUnit: 0)) == .invalidRoundingUnit)
    }

    @Test func fixedForHangoutTooLarge() {
        // Ana gives 2000 towards a 1600 night: others would go below zero.
        let input = HangoutInput(
            members: C.four,
            rules: [.fixedForHangout(C.ana, amt(2000))],
            expenses: [ExpenseInput(total: amt(1600), payer: C.me)]
        )
        #expect(error(input) == .adjustmentTooLarge(C.ana))
    }

    @Test func fixedForHangoutWithNobodyElse() {
        let input = HangoutInput(
            members: [C.me, C.ana],
            rules: [.fixedForHangout(C.ana, amt(100)), .excluded(C.me)],
            expenses: [ExpenseInput(total: amt(1000), payer: C.me)]
        )
        #expect(error(input) == .nothingLeftToSplit(nil, amount: amt(900)))
    }

    @Test func allZeroWeightsLeaveNothingToSplit() {
        let input = HangoutInput(members: [C.me, C.ana], rules: [.weight(C.me, hundredths: 0), .weight(C.ana, hundredths: 0)],
                                 expenses: [expense([])])
        #expect(error(input) == .nothingLeftToSplit(expenseID, amount: amt(1000)))
    }
}

@Suite("Warnings")
struct WarningTests {
    typealias C = Cast

    @Test func poolGetsNothing() throws {
        let bill = ExpenseInput(total: amt(500), payer: C.me, rules: [.fixed(C.ana, amt(500))])
        let result = try SplitEngine.calculate(HangoutInput(members: C.four, expenses: [bill]))
        #expect(result.warnings.contains(.poolGetsNothing(bill.id)))
        #expect(result.owes(C.rafi) == .zero)
    }

    @Test func payerNotSharing() throws {
        let bill = ExpenseInput(total: amt(500), payer: C.me, participants: [C.ana, C.rafi])
        let result = try SplitEngine.calculate(HangoutInput(members: C.four, expenses: [bill]))
        #expect(result.warnings == [.payerNotSharing(bill.id, C.me)])
        #expect(result.transfers.map(\.amount).sum() == amt(500))
    }

    @Test func coveringSomeoneWhoPaysNothing() throws {
        let bill = ExpenseInput(total: amt(500), payer: C.me)
        let input = HangoutInput(
            members: C.four,
            rules: [.excluded(C.sam), .coveredBy(C.sam, coverer: C.rafi, trackIOU: false)],
            expenses: [bill]
        )
        let result = try SplitEngine.calculate(input)
        #expect(result.warnings.contains(.coveringExcludedMember(C.sam)))
    }

    @Test func zeroWeight() throws {
        let bill = ExpenseInput(total: amt(500), payer: C.me, rules: [.weight(C.ana, hundredths: 0)])
        let result = try SplitEngine.calculate(HangoutInput(members: C.four, expenses: [bill]))
        #expect(result.warnings.contains(.zeroWeight(C.ana, bill.id)))
        #expect(result.owes(C.ana) == .zero)
    }
}
