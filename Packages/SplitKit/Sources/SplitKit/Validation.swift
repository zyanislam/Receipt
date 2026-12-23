/// A problem that stops a hangout from being calculated. See docs/SPLIT_RULES.md §8.
public enum SplitError: Error, Hashable, Sendable {
    /// Fixed amounts and extras add up to more than the expense total.
    case overAllocated(ExpenseID, by: Money)
    /// Money is left over but nobody is left to split it.
    /// `expense` is nil when this comes from a fixed-for-hangout adjustment.
    case nothingLeftToSplit(ExpenseID?, amount: Money)
    /// A fixed-for-hangout amount would push someone else's total below zero.
    case adjustmentTooLarge(MemberID)
    /// Members cover each other in a loop.
    case coverageCycle(MemberID)
    /// A member has rules that can't be combined (fixed with extra or weight, excluded with fixed,
    /// fixed-for-hangout with hangout exclusion).
    case conflictingRules(MemberID, ExpenseID?)
    /// The same kind of rule is set twice for one member in one place.
    case duplicateRule(MemberID, ExpenseID?)
    /// A rule is used in the wrong scope (for example `extra` on the whole hangout).
    case invalidScope(MemberID, ExpenseID?)
    /// A fixed amount or extra is for someone who doesn't share this expense.
    case notAParticipant(MemberID, ExpenseID)
    /// An id that isn't a member of the hangout.
    case unknownMember(MemberID)
    case duplicateMember(MemberID)
    case negativeAmount(ExpenseID?)
    case invalidWeight(MemberID)
    case payerNotMember(ExpenseID)
    /// The other payers put in more than the expense total.
    case paidTooMuch(ExpenseID, by: Money)
    case invalidRoundingUnit
}

/// Allowed, but worth showing.
public enum SplitWarning: Hashable, Sendable {
    /// Fixed amounts and extras use up the whole total, so the others pay nothing.
    case poolGetsNothing(ExpenseID)
    /// The payer has no share in the expense ("I paid but didn't eat").
    case payerNotSharing(ExpenseID, MemberID)
    /// A coverage rule points at someone who pays nothing anyway.
    case coveringExcludedMember(MemberID)
    case zeroWeight(MemberID, ExpenseID?)
}
