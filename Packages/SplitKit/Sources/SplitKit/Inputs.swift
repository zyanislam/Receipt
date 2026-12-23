/// One bill inside a hangout.
public struct ExpenseInput: Hashable, Sendable {
    public var id: ExpenseID
    /// Final amount paid, tax and tip included.
    public var total: Money
    /// Pays whatever `coPayers` didn't, and takes rounding leftovers.
    public var payer: MemberID
    /// What others put in. Together at most `total`. Usually empty.
    public var coPayers: [MemberID: Money]
    /// Members sharing this expense, in any order (member order is taken from the hangout).
    /// Empty means every member.
    public var participants: Set<MemberID>
    /// Rules for this expense only.
    public var rules: [Rule]

    public init(
        id: ExpenseID = ExpenseID(),
        total: Money,
        payer: MemberID,
        coPayers: [MemberID: Money] = [:],
        participants: Set<MemberID> = [],
        rules: [Rule] = []
    ) {
        self.id = id
        self.total = total
        self.payer = payer
        self.coPayers = coPayers
        self.participants = participants
        self.rules = rules
    }

    /// What someone paid towards this expense.
    func contribution(of member: MemberID) -> Int64 {
        let others = coPayers.values.sum().minor
        return (member == payer ? total.minor - others : 0) + (coPayers[member]?.minor ?? 0)
    }
}

/// A recorded payment between two members.
public struct PaymentInput: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// Pays back the hangout (counts towards settlement).
        case settlement
        /// Pays back a coverage IOU between two friends.
        case iou
    }

    public var from: MemberID
    public var to: MemberID
    public var amount: Money
    public var kind: Kind

    public init(from: MemberID, to: MemberID, amount: Money, kind: Kind = .settlement) {
        self.from = from
        self.to = to
        self.amount = amount
        self.kind = kind
    }
}

public enum SettlementStyle: Hashable, Sendable {
    /// Fewest transfers: nets everything, then matches largest debtor with largest creditor.
    case simplified
    /// Each member pays back the people who paid the expenses they shared.
    case direct
}

/// Everything the engine needs to calculate a hangout.
public struct HangoutInput: Hashable, Sendable {
    /// Ordered. The order is the tie-break order everywhere.
    public var members: [MemberID]
    /// Rounding unit in minor units: 1 = 0.01, 100 = 1, 1000 = 10 (2-decimal currency).
    public var roundingUnit: Int64
    /// Hangout-scope rules.
    public var rules: [Rule]
    public var expenses: [ExpenseInput]
    public var payments: [PaymentInput]

    public init(
        members: [MemberID],
        roundingUnit: Int64 = 1,
        rules: [Rule] = [],
        expenses: [ExpenseInput] = [],
        payments: [PaymentInput] = []
    ) {
        self.members = members
        self.roundingUnit = roundingUnit
        self.rules = rules
        self.expenses = expenses
        self.payments = payments
    }
}

/// "`from` pays `to` this amount."
public struct Transfer: Hashable, Sendable {
    public var from: MemberID
    public var to: MemberID
    public var amount: Money

    public init(from: MemberID, to: MemberID, amount: Money) {
        self.from = from
        self.to = to
        self.amount = amount
    }
}

public struct HangoutResult: Hashable, Sendable {
    /// Each member's share of each expense, before coverage. Every member of the hangout has an entry.
    public var expenseShares: [ExpenseID: [MemberID: Money]]
    /// Each member's total for the hangout, after fixed-for-hangout adjustments, before coverage.
    public var totals: [MemberID: Money]
    /// What each member is responsible for, after coverage.
    public var responsibility: [MemberID: Money]
    /// What each member paid for expenses.
    public var paid: [MemberID: Money]
    /// Lines that add up to each member's responsibility.
    public var explanations: [MemberID: [ExplanationLine]]
    /// Balance after payments. Positive: is owed money. Negative: owes money.
    public var net: [MemberID: Money]
    /// Payments still needed to settle the hangout.
    public var transfers: [Transfer]
    /// Private coverage IOUs still open (covered member → coverer).
    public var ious: [Transfer]
    public var warnings: [SplitWarning]

    /// A member is settled when their balance is zero.
    public func isSettled(_ member: MemberID) -> Bool { (net[member] ?? .zero).isZero }

    /// The hangout is settled when nobody owes anything.
    public var isSettled: Bool { transfers.isEmpty }
}
