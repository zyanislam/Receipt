/// An exception to the equal split. See docs/SPLIT_RULES.md §2.
public enum Rule: Hashable, Sendable {
    /// Pays nothing for the expense (or the whole hangout, at hangout scope).
    case excluded(MemberID)
    /// Pays exactly this amount for one expense; the rest is split among the others.
    case fixed(MemberID, Money)
    /// Pays exactly this amount across the whole hangout.
    case fixedForHangout(MemberID, Money)
    /// An item charged to this member alone, on top of their share.
    case extra(MemberID, title: String, Money)
    /// Share by weight instead of equally. `hundredths`: 100 = 1×, 150 = 1.5×.
    case weight(MemberID, hundredths: Int)
    /// `coverer` is responsible for this member's share.
    case coveredBy(MemberID, coverer: MemberID, trackIOU: Bool)

    /// The member the rule is about.
    public var member: MemberID {
        switch self {
        case .excluded(let m), .fixed(let m, _), .fixedForHangout(let m, _),
             .extra(let m, _, _), .weight(let m, _), .coveredBy(let m, _, _):
            m
        }
    }
}
