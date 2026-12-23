import Foundation
import SplitKit
import SwiftData

/// What one hangout cost you: your own share, whoever paid the bill.
struct SpendingEntry: Identifiable {
    var hangout: Hangout
    var spent: Money

    var id: PersistentIdentifier { hangout.persistentModelID }
}

/// What every hangout cost you, newest first.
struct Spending {
    var entries: [SpendingEntry] = []
    /// Hangouts that can't be calculated right now, so they're missing from every total.
    var uncounted = 0

    /// Most used first, then alphabetical. Amounts in different currencies are never added up.
    var currencies: [String] {
        let counts = entries.reduce(into: [String: Int]()) { $0[$1.hangout.currencyCode, default: 0] += 1 }
        return counts.keys.sorted { counts[$0]! != counts[$1]! ? counts[$0]! > counts[$1]! : $0 < $1 }
    }
}

@MainActor
final class SpendingService {
    private let context: ModelContext
    private let hangouts: HangoutService

    init(context: ModelContext, hangouts: HangoutService) {
        self.context = context
        self.hangouts = hangouts
    }

    /// Recalculates every hangout that isn't archived. Ones that cost you nothing are left out.
    func spending() -> Spending {
        let descriptor = FetchDescriptor<Hangout>(
            predicate: #Predicate { !$0.isArchived },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        var spending = Spending()
        for hangout in (try? context.fetch(descriptor)) ?? [] {
            guard let me = hangout.orderedPeople.first(where: \.isMe) else { continue }
            guard let result = try? hangouts.calculate(hangout).get() else {
                spending.uncounted += 1
                continue
            }
            let spent = Self.spent(by: me.id, result, payments: hangout.payments ?? [])
            if spent.isPositive { spending.entries.append(SpendingEntry(hangout: hangout, spent: spent)) }
        }
        return spending
    }

    /// Your share after coverage. A share covered as an IOU is paid back, so it belongs to whoever owes it:
    /// what's still open plus what's already paid back is the whole IOU, whatever its state.
    static func spent(by me: UUID, _ result: HangoutResult, payments: [Payment]) -> Money {
        var spent = result.responsibility[MemberID(me)] ?? .zero
        for iou in result.ious {
            if iou.from.rawValue == me { spent += iou.amount }
            if iou.to.rawValue == me { spent -= iou.amount }
        }
        for payment in payments where payment.kind == .iou {
            if payment.fromID == me { spent += Money(minor: payment.amountMinor) }
            if payment.toID == me { spent -= Money(minor: payment.amountMinor) }
        }
        return spent
    }
}
