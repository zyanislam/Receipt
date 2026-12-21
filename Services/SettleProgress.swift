import Foundation
import SplitKit

/// How much of a hangout's settling-up has been paid: "Received 2,900 / 3,800".
/// Counts settlement payments only; IOUs between friends are separate.
struct SettleProgress: Equatable {
    var received: Money
    var total: Money

    init(result: HangoutResult, payments: [Payment]) {
        received = payments
            .filter { $0.kind == .settlement }
            .reduce(Money.zero) { $0 + Money(minor: $1.amountMinor) }
        let remaining = result.transfers.reduce(Money.zero) { $0 + $1.amount }
        total = received + remaining
    }

    /// 0...1. A hangout with nothing to pay counts as done.
    var fraction: Double {
        guard total.isPositive else { return 1 }
        return min(1, Double(received.minor) / Double(total.minor))
    }
}
