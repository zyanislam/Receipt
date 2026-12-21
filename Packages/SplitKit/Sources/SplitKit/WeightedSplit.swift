/// One member's part of a split: the clean share plus whatever rounding handed them.
struct SplitPart: Hashable, Sendable {
    var base: Int64
    var rounding: Int64
    var total: Int64 { base + rounding }

    static let zero = SplitPart(base: 0, rounding: 0)
}

/// Splits an amount by weight in whole rounding units. See docs/SPLIT_RULES.md §5.
enum WeightedSplit {
    /// - Parameters:
    ///   - amount: minor units; may be negative (split as positive, then negated).
    ///   - pool: members in tie-break order with weights ≥ 0. Members with weight 0 get 0.
    ///     When `amount` isn't zero at least one weight must be positive.
    ///   - unit: rounding unit in minor units, ≥ 1.
    ///   - payer: gets leftover units first on ties, and the sub-unit residue, when in the pool.
    /// - Returns: a part for every pool member; the parts add up to exactly `amount`.
    static func split(
        _ amount: Int64,
        pool: [(member: MemberID, weight: Int64)],
        unit: Int64,
        payer: MemberID?
    ) -> [MemberID: SplitPart] {
        var parts = Dictionary(uniqueKeysWithValues: pool.map { ($0.member, SplitPart.zero) })
        guard amount != 0 else { return parts }

        if amount < 0 {
            return split(-amount, pool: pool, unit: unit, payer: payer).mapValues {
                SplitPart(base: -$0.base, rounding: -$0.rounding)
            }
        }

        let sharing = pool.enumerated().filter { $0.element.weight > 0 }
        precondition(!sharing.isEmpty, "WeightedSplit needs a positive weight to split \(amount)")

        let units = amount / unit
        let residue = amount % unit
        let totalWeight = sharing.reduce(Int128(0)) { $0 + Int128($1.element.weight) }

        struct Slot {
            var index: Int
            var member: MemberID
            var floorUnits: Int64
            var fraction: Int128
        }

        var slots = sharing.map { entry -> Slot in
            let exact = Int128(units) * Int128(entry.element.weight)
            return Slot(
                index: entry.offset,
                member: entry.element.member,
                floorUnits: Int64(exact / totalWeight),
                fraction: exact % totalWeight
            )
        }

        let leftover = units - slots.reduce(0) { $0 + $1.floorUnits }
        slots.sort { a, b in
            if a.fraction != b.fraction { return a.fraction > b.fraction }
            let aIsPayer = a.member == payer
            let bIsPayer = b.member == payer
            if aIsPayer != bIsPayer { return aIsPayer }
            return a.index < b.index
        }

        for (rank, slot) in slots.enumerated() {
            let extraUnit: Int64 = rank < leftover ? 1 : 0
            parts[slot.member] = SplitPart(base: slot.floorUnits * unit, rounding: extraUnit * unit)
        }

        if residue > 0 {
            let taker = sharing.first { $0.element.member == payer }?.element.member
                ?? sharing[0].element.member
            parts[taker]!.rounding += residue
        }
        return parts
    }
}
