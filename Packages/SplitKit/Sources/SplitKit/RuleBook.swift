/// Rules sorted by scope and member, checked once. Answers "what applies to this member here?"
struct RuleBook {
    struct Coverage: Hashable {
        var coverer: MemberID
        var trackIOU: Bool
    }

    /// What decides a member's share of one expense.
    enum ShareMode: Hashable {
        case weighted(hundredths: Int)
        case excluded
        case fixed(Money)
    }

    struct ExpenseRules {
        var excluded: Set<MemberID> = []
        var fixed: [MemberID: Money] = [:]
        var extras: [MemberID: [(title: String, amount: Money)]] = [:]
        var weight: [MemberID: Int] = [:]
        var coverage: [MemberID: Coverage] = [:]
    }

    let members: [MemberID]
    let memberIndex: [MemberID: Int]

    private(set) var hangoutExcluded: Set<MemberID> = []
    private(set) var hangoutWeight: [MemberID: Int] = [:]
    private(set) var hangoutCoverage: [MemberID: Coverage] = [:]
    /// In member order.
    private(set) var fixedForHangout: [(member: MemberID, amount: Money)] = []
    private(set) var expenseRules: [ExpenseID: ExpenseRules] = [:]
    private(set) var warnings: [SplitWarning] = []

    init(_ input: HangoutInput) throws(SplitError) {
        guard input.roundingUnit >= 1 else { throw .invalidRoundingUnit }

        var index: [MemberID: Int] = [:]
        for (i, member) in input.members.enumerated() {
            guard index[member] == nil else { throw .duplicateMember(member) }
            index[member] = i
        }
        members = input.members
        memberIndex = index

        try readHangoutRules(input.rules)
        for expense in input.expenses {
            try readExpenseRules(expense)
        }
        for payment in input.payments {
            try requireMember(payment.from)
            try requireMember(payment.to)
            guard payment.amount.isPositive else { throw .negativeAmount(nil) }
        }
        try checkCycles(input.expenses)
    }

    // MARK: Lookups

    func shareMode(of member: MemberID, in expense: ExpenseID) -> ShareMode {
        let rules = expenseRules[expense] ?? ExpenseRules()
        if let amount = rules.fixed[member] { return .fixed(amount) }
        if rules.excluded.contains(member) { return .excluded }
        if let weight = rules.weight[member] { return .weighted(hundredths: weight) }
        if hangoutExcluded.contains(member) { return .excluded }
        return .weighted(hundredths: hangoutWeight[member] ?? 100)
    }

    func extras(of member: MemberID, in expense: ExpenseID) -> [(title: String, amount: Money)] {
        expenseRules[expense]?.extras[member] ?? []
    }

    /// The coverage that applies to `member`. `expense` nil = hangout-level amounts.
    func coverage(of member: MemberID, in expense: ExpenseID?) -> Coverage? {
        if let expense, let rule = expenseRules[expense]?.coverage[member] { return rule }
        return hangoutCoverage[member]
    }

    /// The chain from `member` to whoever finally pays: each hop is (covered, coverage).
    /// Empty when nobody covers them. Cycles are rejected in `init`.
    func coverageChain(of member: MemberID, in expense: ExpenseID?) -> [(member: MemberID, coverage: Coverage)] {
        var chain: [(member: MemberID, coverage: Coverage)] = []
        var current = member
        while let rule = coverage(of: current, in: expense) {
            chain.append((current, rule))
            current = rule.coverer
        }
        return chain
    }

    // MARK: Reading rules

    private mutating func readHangoutRules(_ rules: [Rule]) throws(SplitError) {
        var fixed: [MemberID: Money] = [:]
        for rule in rules {
            try requireMember(rule.member)
            let member = rule.member
            switch rule {
            case .excluded:
                guard hangoutExcluded.insert(member).inserted else { throw .duplicateRule(member, nil) }
            case .weight(_, let hundredths):
                guard hangoutWeight[member] == nil else { throw .duplicateRule(member, nil) }
                try checkWeight(hundredths, member: member, expense: nil)
                hangoutWeight[member] = hundredths
            case .coveredBy(_, let coverer, let trackIOU):
                try requireMember(coverer)
                guard hangoutCoverage[member] == nil else { throw .duplicateRule(member, nil) }
                guard coverer != member else { throw .coverageCycle(member) }
                hangoutCoverage[member] = Coverage(coverer: coverer, trackIOU: trackIOU)
            case .fixedForHangout(_, let amount):
                guard fixed[member] == nil else { throw .duplicateRule(member, nil) }
                guard !amount.isNegative else { throw .negativeAmount(nil) }
                fixed[member] = amount
            case .fixed, .extra:
                throw .invalidScope(member, nil)
            }
        }
        for member in fixed.keys where hangoutExcluded.contains(member) {
            throw .conflictingRules(member, nil)
        }
        fixedForHangout = members.compactMap { member in fixed[member].map { (member, $0) } }
    }

    private mutating func readExpenseRules(_ expense: ExpenseInput) throws(SplitError) {
        let id = expense.id
        guard memberIndex[expense.payer] != nil else { throw .payerNotMember(id) }
        guard !expense.total.isNegative else { throw .negativeAmount(id) }
        guard expense.coPayers.keys.allSatisfy({ memberIndex[$0] != nil && $0 != expense.payer }) else { throw .payerNotMember(id) }
        guard expense.coPayers.values.allSatisfy({ !$0.isNegative }) else { throw .negativeAmount(id) }
        let tooMuch = expense.coPayers.values.sum() - expense.total
        guard !tooMuch.isPositive else { throw .paidTooMuch(id, by: tooMuch) }
        for member in expense.participants { try requireMember(member) }
        let sharing = expense.participants.isEmpty ? Set(members) : expense.participants

        var rules = ExpenseRules()
        for rule in expense.rules {
            try requireMember(rule.member)
            let member = rule.member
            switch rule {
            case .excluded:
                guard rules.excluded.insert(member).inserted else { throw .duplicateRule(member, id) }
            case .fixed(_, let amount):
                guard rules.fixed[member] == nil else { throw .duplicateRule(member, id) }
                guard !amount.isNegative else { throw .negativeAmount(id) }
                guard sharing.contains(member) else { throw .notAParticipant(member, id) }
                rules.fixed[member] = amount
            case .extra(_, let title, let amount):
                guard !amount.isNegative else { throw .negativeAmount(id) }
                guard sharing.contains(member) else { throw .notAParticipant(member, id) }
                rules.extras[member, default: []].append((title, amount))
            case .weight(_, let hundredths):
                guard rules.weight[member] == nil else { throw .duplicateRule(member, id) }
                try checkWeight(hundredths, member: member, expense: id)
                rules.weight[member] = hundredths
            case .coveredBy(_, let coverer, let trackIOU):
                try requireMember(coverer)
                guard rules.coverage[member] == nil else { throw .duplicateRule(member, id) }
                guard coverer != member else { throw .coverageCycle(member) }
                rules.coverage[member] = Coverage(coverer: coverer, trackIOU: trackIOU)
            case .fixedForHangout:
                throw .invalidScope(member, id)
            }
        }

        for member in rules.fixed.keys {
            let hasExtras = !(rules.extras[member] ?? []).isEmpty
            if hasExtras || rules.weight[member] != nil || rules.excluded.contains(member) {
                throw .conflictingRules(member, id)
            }
        }
        for member in rules.excluded where rules.weight[member] != nil {
            throw .conflictingRules(member, id)
        }
        expenseRules[id] = rules
    }

    private mutating func checkWeight(_ hundredths: Int, member: MemberID, expense: ExpenseID?) throws(SplitError) {
        guard hundredths >= 0 else { throw .invalidWeight(member) }
        if hundredths == 0 { warnings.append(.zeroWeight(member, expense)) }
    }

    private func requireMember(_ member: MemberID) throws(SplitError) {
        guard memberIndex[member] != nil else { throw .unknownMember(member) }
    }

    private func checkCycles(_ expenses: [ExpenseInput]) throws(SplitError) {
        let contexts: [ExpenseID?] = [nil] + expenses.map(\.id)
        for context in contexts {
            for member in members {
                var seen: Set<MemberID> = [member]
                var current = member
                while let rule = coverage(of: current, in: context) {
                    guard seen.insert(rule.coverer).inserted else { throw .coverageCycle(member) }
                    current = rule.coverer
                }
            }
        }
    }
}
