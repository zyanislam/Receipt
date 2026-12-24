import SwiftUI
import WidgetKit

@main
struct ReceiptWidgets: WidgetBundle {
    var body: some Widget { BalanceWidget() }
}

/// What you're owed and what you owe. Tapping it opens the app.
struct BalanceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetBalance.kind, provider: BalanceProvider()) { entry in
            BalanceWidgetView(balance: entry.balance)
                .containerBackground(Theme.Color.slip, for: .widget)
        }
        .configurationDisplayName("Balance")
        .description("What you're owed and what you owe.")
        .supportedFamilies([.systemSmall])
    }
}

struct BalanceEntry: TimelineEntry {
    let date: Date
    let balance: WidgetBalance
}

/// Shows whatever the app wrote last. The app asks for a new one when that changes, so nothing is scheduled.
struct BalanceProvider: TimelineProvider {
    /// Made up, for the widget gallery.
    private static let example = WidgetBalance(state: .open, owedToYou: ["1,250"], youOwe: ["400"])

    private var now: BalanceEntry {
        BalanceEntry(date: .now, balance: WidgetBalance.folder.flatMap(WidgetBalance.read) ?? WidgetBalance(state: .empty))
    }

    func placeholder(in context: Context) -> BalanceEntry { BalanceEntry(date: .now, balance: Self.example) }

    func getSnapshot(in context: Context, completion: @escaping (BalanceEntry) -> Void) {
        let now = now
        completion(context.isPreview && now.balance.state == .empty ? placeholder(in: context) : now)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BalanceEntry>) -> Void) {
        completion(Timeline(entries: [now], policy: .never))
    }
}
