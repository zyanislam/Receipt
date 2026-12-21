/// The result of splitting one expense, before coverage.
struct ExpenseSplit {
    var expense: ExpenseID
    /// Every member of the hangout, 0 when not sharing.
    var shares: [MemberID: Int64]
    var lines: [MemberID: [ExplanationLine]]
    var warnings: [SplitWarning]
}

/// Splits one expense. See docs/SPLIT_RULES.md §3, steps 1–6.
enum ExpenseSplitter {
    static func split(_ expense: ExpenseInput, rules: RuleBook, unit: Int64) throws(SplitError) -> ExpenseSplit {
        let id = expense.id
        let participants = expense.participants.isEmpty
            ? rules.members
            : rules.members.filter(expense.participants.contains)

        var shares = Dictionary(uniqueKeysWithValues: rules.members.map { ($0, Int64(0)) })
        var lines: [MemberID: [ExplanationLine]] = [:]
        var warnings: [SplitWarning] = []
        func add(_ member: MemberID, _ kind: ExplanationLine.Kind, _ amount: Int64) {
            guard amount != 0 else { return }
            shares[member, default: 0] += amount
            lines[member, default: []].append(ExplanationLine(expense: id, kind: kind, amount: Money(minor: amount)))
        }

        // Steps 1–4: who's in the pool, and what's left for it.
        var pool: [(member: MemberID, weight: Int64)] = []
        var remainder = expense.total.minor
        for member in participants {
            switch rules.shareMode(of: member, in: id) {
            case .fixed(let amount):
                remainder -= amount.minor
                add(member, .fixed, amount.minor)
            case .excluded:
                break
            case .weighted(let hundredths):
                pool.append((member, Int64(hundredths)))
            }
            for extra in rules.extras(of: member, in: id) {
                remainder -= extra.amount.minor
                add(member, .extra(title: extra.title), extra.amount.minor)
            }
        }

        if remainder < 0 {
            throw .overAllocated(id, by: Money(minor: -remainder))
        }
        let sharing = pool.filter { $0.weight > 0 }
        if remainder > 0 && sharing.isEmpty {
            throw .nothingLeftToSplit(id, amount: Money(minor: remainder))
        }
        if remainder == 0 && !pool.isEmpty && expense.total.isPositive {
            warnings.append(.poolGetsNothing(id))
        }

        // Step 5: weighted split of the remainder.
        let parts = WeightedSplit.split(remainder, pool: pool, unit: unit, payer: expense.payer)
        let isEqual = Set(sharing.map(\.weight)).count <= 1
        for (member, weight) in sharing {
            let part = parts[member] ?? .zero
            let kind: ExplanationLine.Kind = isEqual
                ? .equalShare(among: sharing.count)
                : .weightedShare(hundredths: Int(weight))
            add(member, kind, part.base)
            add(member, .rounding, part.rounding)
        }

        if expense.total.isPositive && shares[expense.payer] == 0 {
            warnings.append(.payerNotSharing(id, expense.payer))
        }
        return ExpenseSplit(expense: id, shares: shares, lines: lines, warnings: warnings)
    }
}
