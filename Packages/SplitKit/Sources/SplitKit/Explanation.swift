/// One line of a member's breakdown. A member's lines always add up to their responsibility.
public struct ExplanationLine: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// Equal part of the split, among this many people.
        case equalShare(among: Int)
        /// Weighted part of the split.
        case weightedShare(hundredths: Int)
        case fixed
        case extra(title: String)
        /// Leftover from rounding (the payer usually takes it).
        case rounding
        /// Change caused by a member's fixed-for-hangout amount. On that member's own lines
        /// it brings their total to the fixed amount.
        case hangoutAdjustment(for: MemberID)
        /// Taking on someone else's share.
        case covering(MemberID)
        /// Share moved to the coverer (negative amount).
        case coveredBy(MemberID)
    }

    /// The expense this line belongs to, or nil for hangout-level lines.
    public var expense: ExpenseID?
    public var kind: Kind
    public var amount: Money

    public init(expense: ExpenseID?, kind: Kind, amount: Money) {
        self.expense = expense
        self.kind = kind
        self.amount = amount
    }
}
