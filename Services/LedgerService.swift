import Foundation
import SplitKit
import SwiftData

/// One person's part in one hangout, from your point of view.
struct LedgerEntry: Identifiable {
    var hangout: Hangout
    /// Positive: they owe you. Negative: you owe them. Hangout settlement plus open IOUs between you.
    var withMe: Money
    /// Everything they still owe anyone in this hangout.
    var owesAnyone: Money
    var hasError: Bool

    var id: PersistentIdentifier { hangout.persistentModelID }
    var currency: String { hangout.currencyCode }
}

/// Everything one person still owes or is owed, across hangouts.
struct PersonLedger {
    var entries: [LedgerEntry] = []

    /// Positive amounts: they owe you. Negative: you owe them.
    var withMe: Amounts {
        entries.reduce(into: Amounts()) { $0.add($1.withMe, currency: $1.currency) }
    }

    var owesAnyone: Amounts {
        entries.reduce(into: Amounts()) { $0.add($1.owesAnyone, currency: $1.currency) }
    }
}

/// Balances across every hangout: who owes you, who you owe, and each person's history.
struct Ledger {
    var people: [UUID: PersonLedger] = [:]
    var owedToMe = Amounts()
    var iOwe = Amounts()

    func person(_ id: UUID) -> PersonLedger { people[id] ?? PersonLedger() }
}

@MainActor
final class LedgerService {
    private let context: ModelContext
    private let hangouts: HangoutService

    init(context: ModelContext, hangouts: HangoutService) {
        self.context = context
        self.hangouts = hangouts
    }

    /// Recalculates every hangout that isn't archived, newest first.
    func ledger() -> Ledger {
        let descriptor = FetchDescriptor<Hangout>(
            predicate: #Predicate { !$0.isArchived },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        let all = (try? context.fetch(descriptor)) ?? []
        var ledger = Ledger()

        for hangout in all {
            let meID = hangout.orderedPeople.first(where: \.isMe)?.id
            let result = try? hangouts.calculate(hangout).get()
            let transfers = (result?.transfers ?? []) + (result?.ious ?? [])

            for person in hangout.orderedPeople where !person.isMe {
                var withMe = Money.zero
                var owesAnyone = Money.zero
                for transfer in transfers {
                    if transfer.from.rawValue == person.id && transfer.to.rawValue == meID { withMe += transfer.amount }
                    if transfer.to.rawValue == person.id && transfer.from.rawValue == meID { withMe -= transfer.amount }
                }
                for transfer in result?.transfers ?? [] where transfer.from.rawValue == person.id {
                    owesAnyone += transfer.amount
                }
                ledger.people[person.id, default: PersonLedger()].entries.append(
                    LedgerEntry(hangout: hangout, withMe: withMe, owesAnyone: owesAnyone, hasError: result == nil)
                )
            }

            for transfer in transfers {
                if transfer.to.rawValue == meID { ledger.owedToMe.add(transfer.amount, currency: hangout.currencyCode) }
                if transfer.from.rawValue == meID { ledger.iOwe.add(transfer.amount, currency: hangout.currencyCode) }
            }
        }
        return ledger
    }
}
