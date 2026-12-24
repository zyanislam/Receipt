/// One line of a receipt, and who had it.
public struct ReceiptItem: Hashable, Sendable {
    public var title: String
    /// The printed price, before tax and tip. Not negative.
    public var amount: Money
    /// In tie-break order. Empty = everyone.
    public var members: [MemberID]

    public init(title: String, amount: Money, members: [MemberID] = []) {
        self.title = title
        self.amount = amount
        self.members = members
    }
}

/// Turns a receipt's lines into extras for one expense. See docs/SPLIT_RULES.md §11.
public enum ReceiptSplit {
    public struct Extra: Hashable, Sendable {
        public var member: MemberID
        public var title: String
        public var amount: Money
        /// How many people shared the item, counting this one.
        public var among: Int
    }

    /// What each person had, with its part of the tax, tip and discounts. Everything nobody claimed is left
    /// out: the engine splits what remains of `total` equally. The result never adds up to more than `total`.
    public static func extras(items: [ReceiptItem], total: Money) -> [Extra] {
        let items = items.filter { $0.amount.isPositive }
        guard total.isPositive, !items.isEmpty else { return [] }
        // Tax, tip and discounts are whatever separates the lines from the total, shared in proportion.
        let scaled = share(total.minor, by: items.map(\.amount.minor))
        return zip(items, scaled).flatMap { item, amount in
            zip(item.members, share(amount, by: item.members.map { _ in 1 })).compactMap { member, part in
                part > 0 ? Extra(member: member, title: item.title, amount: Money(minor: part), among: item.members.count) : nil
            }
        }
    }

    /// The extras an expense's items make, worked out each time so they can't go stale. What was set by hand wins:
    /// fixed amounts and other extras come off the total first, and the items share what's left. Someone with a
    /// fixed amount pays exactly that, so what they had is shared like anything nobody claimed.
    /// - Parameters:
    ///   - rules: the expense's own rules.
    ///   - participants: who shares the expense. Empty means every member, and items of anyone else are shared.
    public static func rules(items: [ReceiptItem], total: Money, besides rules: [Rule], participants: Set<MemberID>) -> [Rule] {
        func isIn(_ member: MemberID) -> Bool { participants.isEmpty || participants.contains(member) }
        var left = total
        var fixed: Set<MemberID> = []
        for rule in rules where isIn(rule.member) {
            switch rule {
            case .fixed(let member, let amount):
                fixed.insert(member)
                left -= amount
            case .extra(_, _, let amount):
                left -= amount
            case .excluded, .fixedForHangout, .weight, .coveredBy:
                break
            }
        }
        let items = items.map { item in
            ReceiptItem(title: item.title, amount: item.amount, members: item.members.filter { isIn($0) && !fixed.contains($0) })
        }
        return extras(items: items, total: left).map {
            .extra($0.member, title: $0.among > 1 ? "\($0.title) ÷\($0.among)" : $0.title, $0.amount)
        }
    }

    /// Splits an amount by weight to the last minor unit: floors first, then one each to the largest fractions,
    /// earlier ones first on ties.
    public static func share(_ amount: Int64, by weights: [Int64]) -> [Int64] {
        let whole = weights.reduce(Int128(0)) { $0 + Int128($1) }
        guard whole > 0 else { return weights.map { _ in 0 } }
        let exact = weights.map { Int128(amount) * Int128($0) }
        var parts = exact.map { Int64($0 / whole) }
        let left = Int(amount - parts.reduce(0, +))
        let order = exact.indices.sorted { a, b in
            let x = exact[a] % whole, y = exact[b] % whole
            return x == y ? a < b : x > y
        }
        for index in order.prefix(left) { parts[index] += 1 }
        return parts
    }
}
