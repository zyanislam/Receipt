import Foundation
import SplitKit
import SwiftData

/// Keeps the Home Screen widget's copy of your balance up to date.
@MainActor
final class WidgetService {
    private let context: ModelContext
    private let ledger: LedgerService
    private let lock: AppLock
    private let folder: URL?
    /// Asks iOS to draw the widget again. It only allows so many a day, so this is for real changes.
    var onChange: () -> Void = {}

    init(context: ModelContext, ledger: LedgerService, lock: AppLock, folder: URL?) {
        self.context = context
        self.ledger = ledger
        self.lock = lock
        self.folder = folder
    }

    func update() {
        guard let folder else { return }
        let balance = balance()
        guard balance != WidgetBalance.read(from: folder) else { return }
        guard (try? balance.write(to: folder)) != nil else { return }
        onChange()
    }

    private func balance() -> WidgetBalance {
        if lock.isOn { return WidgetBalance(state: .hidden) }
        let hangouts = FetchDescriptor<Hangout>(predicate: #Predicate { !$0.isArchived })
        guard ((try? context.fetchCount(hangouts)) ?? 0) > 0 else { return WidgetBalance(state: .empty) }
        let ledger = ledger.ledger()
        guard !ledger.owedToMe.isZero || !ledger.iOwe.isZero else { return WidgetBalance(state: .square) }
        return WidgetBalance(state: .open, owedToYou: ledger.owedToMe.lines(), youOwe: ledger.iOwe.lines())
    }
}
