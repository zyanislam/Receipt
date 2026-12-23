/// The single entry point. See docs/SPLIT_RULES.md.
public enum SplitEngine {
    /// Calculates shares, responsibility, balances and the transfers needed to settle.
    /// Same input, same output: nothing depends on dictionary or set order.
    public static func calculate(
        _ input: HangoutInput,
        style: SettlementStyle = .simplified
    ) throws(SplitError) -> HangoutResult {
        try HangoutCalculator(input).run(style: style)
    }
}

/// See docs/SPLIT_RULES.md §4.
struct HangoutCalculator {
    let input: HangoutInput
    let rules: RuleBook
    var members: [MemberID] { rules.members }

    init(_ input: HangoutInput) throws(SplitError) {
        self.input = input
        self.rules = try RuleBook(input)
    }

    func run(style: SettlementStyle) throws(SplitError) -> HangoutResult {
        var warnings = rules.warnings
        let unit = input.roundingUnit

        // 1. Every expense.
        var splits: [ExpenseSplit] = []
        for expense in input.expenses {
            let split = try ExpenseSplitter.split(expense, rules: rules, unit: unit)
            splits.append(split)
            warnings += split.warnings
        }

        // 2. Totals before coverage.
        var totals = Dictionary(uniqueKeysWithValues: members.map { ($0, Int64(0)) })
        for split in splits {
            for (member, share) in split.shares { totals[member, default: 0] += share }
        }

        var paid = Dictionary(uniqueKeysWithValues: members.map { ($0, Int64(0)) })
        for expense in input.expenses {
            for member in members { paid[member]! += expense.contribution(of: member) }
        }
        // Whoever paid the most; ties go to the earlier member. Takes rounding leftovers of
        // hangout-level adjustments, and in direct mode collects those adjustments.
        let mainPayer = members.max { a, b in
            paid[a]! != paid[b]! ? paid[a]! < paid[b]! : rules.memberIndex[a]! > rules.memberIndex[b]!
        }

        // 3. Fixed for the whole hangout.
        var adjustments = Dictionary(uniqueKeysWithValues: members.map { ($0, Int64(0)) })
        var adjustmentLines: [MemberID: [ExplanationLine]] = [:]
        let fixedMembers = Set(rules.fixedForHangout.map(\.member))
        for (fixedMember, amount) in rules.fixedForHangout {
            let change = amount.minor - totals[fixedMember]!
            guard change != 0 else { continue }
            totals[fixedMember]! += change
            adjustments[fixedMember]! += change
            adjustmentLines[fixedMember, default: []].append(
                ExplanationLine(expense: nil, kind: .hangoutAdjustment(for: fixedMember), amount: Money(minor: change))
            )

            let toSpread = -change
            let eligible = members.filter {
                !fixedMembers.contains($0) && !rules.hangoutExcluded.contains($0) && totals[$0]! > 0
            }
            guard !eligible.isEmpty else {
                throw .nothingLeftToSplit(nil, amount: Money(minor: abs(toSpread)))
            }
            let available = eligible.reduce(Int64(0)) { $0 + totals[$1]! }
            if toSpread < 0 && -toSpread > available { throw .adjustmentTooLarge(fixedMember) }

            let parts = WeightedSplit.split(
                toSpread,
                pool: eligible.map { ($0, totals[$0]!) },
                unit: unit,
                payer: mainPayer
            )
            for member in eligible {
                let part = parts[member]!.total
                guard part != 0 else { continue }
                totals[member]! += part
                adjustments[member]! += part
                guard totals[member]! >= 0 else { throw .adjustmentTooLarge(fixedMember) }
                adjustmentLines[member, default: []].append(
                    ExplanationLine(expense: nil, kind: .hangoutAdjustment(for: fixedMember), amount: Money(minor: part))
                )
            }
        }

        // 4. Coverage: move shares to whoever finally pays, per expense and for hangout-level amounts.
        var responsibility = Dictionary(uniqueKeysWithValues: members.map { ($0, Int64(0)) })
        var explanations = Dictionary(uniqueKeysWithValues: members.map { ($0, [ExplanationLine]()) })
        var perExpenseResponsibility: [ExpenseID: [MemberID: Int64]] = [:]
        var iouOwed: [Pair: Int64] = [:]

        func assign(_ amount: Int64, of member: MemberID, in expense: ExpenseID?) -> MemberID {
            let chain = rules.coverageChain(of: member, in: expense)
            let payer = chain.last?.coverage.coverer ?? member
            if payer != member && amount != 0 {
                explanations[member]!.append(ExplanationLine(expense: expense, kind: .coveredBy(payer), amount: Money(minor: -amount)))
                explanations[payer]!.append(ExplanationLine(expense: expense, kind: .covering(member), amount: Money(minor: amount)))
                for hop in chain where hop.coverage.trackIOU {
                    iouOwed[Pair(from: hop.member, to: hop.coverage.coverer), default: 0] += amount
                }
            }
            responsibility[payer]! += amount
            return payer
        }

        for split in splits {
            var expenseResponsibility: [MemberID: Int64] = [:]
            for member in members {
                explanations[member]! += split.lines[member] ?? []
                let share = split.shares[member] ?? 0
                guard share != 0 else { continue }
                let payer = assign(share, of: member, in: split.expense)
                expenseResponsibility[payer, default: 0] += share
            }
            perExpenseResponsibility[split.expense] = expenseResponsibility
        }
        var adjustmentResponsibility: [MemberID: Int64] = [:]
        for member in members {
            explanations[member]! += adjustmentLines[member] ?? []
            let amount = adjustments[member]!
            guard amount != 0 else { continue }
            let payer = assign(amount, of: member, in: nil)
            adjustmentResponsibility[payer, default: 0] += amount
        }

        warnings += coverageWarnings(splits: splits, totals: totals)

        // 5. Settlement.
        let settlementPayments = input.payments.filter { $0.kind == .settlement }
        var net = Dictionary(uniqueKeysWithValues: members.map { ($0, paid[$0]! - responsibility[$0]!) })
        for payment in settlementPayments {
            net[payment.from]! += payment.amount.minor
            net[payment.to]! -= payment.amount.minor
        }

        let settlement = Settlement(order: rules.memberIndex)
        let transfers: [Transfer]
        switch style {
        case .simplified:
            transfers = settlement.simplified(net: net, members: members)
        case .direct:
            var owed: [Pair: Int64] = [:]
            for expense in input.expenses {
                let responsible = perExpenseResponsibility[expense.id] ?? [:]
                for (pair, amount) in settlement.within(members.map { ($0, expense.contribution(of: $0) - (responsible[$0] ?? 0)) }) {
                    owed[pair, default: 0] += amount
                }
            }
            if let mainPayer {
                for (member, amount) in adjustmentResponsibility where member != mainPayer {
                    owed[Pair(from: member, to: mainPayer), default: 0] += amount
                }
            }
            transfers = settlement.netted(owed, payments: settlementPayments, members: members)
        }

        let ious = settlement.netted(
            iouOwed,
            payments: input.payments.filter { $0.kind == .iou },
            members: members
        )

        return HangoutResult(
            expenseShares: Dictionary(uniqueKeysWithValues: splits.map { split in
                (split.expense, split.shares.mapValues { Money(minor: $0) })
            }),
            totals: totals.mapValues { Money(minor: $0) },
            responsibility: responsibility.mapValues { Money(minor: $0) },
            paid: paid.mapValues { Money(minor: $0) },
            explanations: explanations,
            net: net.mapValues { Money(minor: $0) },
            transfers: transfers,
            ious: ious,
            warnings: warnings.uniqued()
        )
    }

    /// Coverage rules pointing at someone who pays nothing in that place.
    private func coverageWarnings(splits: [ExpenseSplit], totals: [MemberID: Int64]) -> [SplitWarning] {
        var warnings: [SplitWarning] = []
        for member in members where rules.coverage(of: member, in: nil) != nil && totals[member] == 0 {
            warnings.append(.coveringExcludedMember(member))
        }
        for split in splits {
            for member in members {
                let hasExpenseRule = rules.expenseRules[split.expense]?.coverage[member] != nil
                if hasExpenseRule && split.shares[member] == 0 {
                    warnings.append(.coveringExcludedMember(member))
                }
            }
        }
        return warnings
    }
}

struct Pair: Hashable {
    var from: MemberID
    var to: MemberID
}

extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen: Set<Element> = []
        return filter { seen.insert($0).inserted }
    }
}
