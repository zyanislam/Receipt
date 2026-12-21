/// Turns balances into transfers. See docs/SPLIT_RULES.md §6.
struct Settlement {
    let order: [MemberID: Int]

    /// Fewest transfers: repeatedly match the largest debtor with the largest creditor.
    /// Ties go by member order. At most n − 1 transfers.
    func simplified(net: [MemberID: Int64], members: [MemberID]) -> [Transfer] {
        var balance = net
        var transfers: [Transfer] = []
        while true {
            let debtor = largest(members.filter { balance[$0]! < 0 }) { -balance[$0]! }
            let creditor = largest(members.filter { balance[$0]! > 0 }) { balance[$0]! }
            guard let debtor, let creditor else { break }
            let amount = min(-balance[debtor]!, balance[creditor]!)
            transfers.append(Transfer(from: debtor, to: creditor, amount: Money(minor: amount)))
            balance[debtor]! += amount
            balance[creditor]! -= amount
        }
        return transfers
    }

    /// Pairwise debts, minus payments between the pair, with opposite directions cancelled.
    /// Sorted by member order of payer, then receiver.
    func netted(_ owed: [Pair: Int64], payments: [PaymentInput], members: [MemberID]) -> [Transfer] {
        var owed = owed
        for payment in payments {
            owed[Pair(from: payment.from, to: payment.to), default: 0] -= payment.amount.minor
        }
        var transfers: [Transfer] = []
        for (i, a) in members.enumerated() {
            for b in members[(i + 1)...] {
                let value = (owed[Pair(from: a, to: b)] ?? 0) - (owed[Pair(from: b, to: a)] ?? 0)
                if value > 0 {
                    transfers.append(Transfer(from: a, to: b, amount: Money(minor: value)))
                } else if value < 0 {
                    transfers.append(Transfer(from: b, to: a, amount: Money(minor: -value)))
                }
            }
        }
        return transfers.sorted {
            order[$0.from]! != order[$1.from]! ? order[$0.from]! < order[$1.from]! : order[$0.to]! < order[$1.to]!
        }
    }

    private func largest(_ candidates: [MemberID], by value: (MemberID) -> Int64) -> MemberID? {
        var best: MemberID?
        for member in candidates where best == nil || value(member) > value(best!) {
            best = member
        }
        return best
    }
}
