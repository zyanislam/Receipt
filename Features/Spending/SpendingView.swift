import SplitKit
import SwiftData
import SwiftUI

/// What hangouts cost you, by month or year: the total, what it went on and who you were with.
struct SpendingView: View {
    @Environment(AppServices.self) private var services
    /// Recalculate when any hangout changes.
    @Query private var hangouts: [Hangout]

    @State private var span: SpendingPeriod.Span
    @State private var currency: String?
    @State private var selected: Date?
    @State private var showsAllFriends = false

    private static let friendsShown = 5

    /// Previews can start on another month, year or currency.
    init(span: SpendingPeriod.Span = .month, currency: String? = nil, selected: Date? = nil) {
        _span = State(initialValue: span)
        _currency = State(initialValue: currency)
        _selected = State(initialValue: selected)
    }

    var body: some View {
        let spending = services.spending.spending()
        let currencies = spending.currencies
        let code = currency.flatMap { currencies.contains($0) ? $0 : nil } ?? currencies.first
        let periods = code.map { spending.periods(by: span, currency: $0) } ?? []

        List {
            // Until you tap a bar: the last month or year you spent anything.
            if let code, let period = periods.first(where: { $0.start == selected }) ?? periods.last(where: { !$0.entries.isEmpty }) {
                let formatter = MoneyFormatter(currencyCode: code)
                choices(currencies, code)
                headline(period, formatter)
                if periods.count > 1 {
                    SpendingBars(periods: periods, span: span, formatter: formatter, selected: period.start) { selected = $0 }
                        // Opens on the chosen bar again.
                        .id("\(span)-\(code)")
                        .receiptRow(rule: false, horizontal: 0)
                }
                kinds(period, formatter)
                friends(period, formatter)
                hangoutRows(period, formatter)
                note(spending.uncounted)
            } else {
                ContentUnavailableView("Nothing spent yet", systemImage: "chart.bar",
                                       description: Text("Add an expense to a hangout and your share shows up here."))
                    .receiptRow(rule: false)
                note(spending.uncounted, explains: false)
            }
        }
        .receiptList()
        .navigationTitle("Spending")
        .navigationBarTitleDisplayMode(.large)
        .animation(.snappy, value: selected)
        .animation(.snappy, value: showsAllFriends)
        .sensoryFeedback(.selection, trigger: selected)
    }

    @ViewBuilder
    private func choices(_ currencies: [String], _ code: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            ReceiptChoice(title: String(localized: "By"), options: SpendingPeriod.Span.allCases, selection: Binding {
                span
            } set: { new in
                span = new
                selected = nil
            }) { $0.label }
            if currencies.count > 1 {
                ChipRow {
                    ReceiptChoice(title: String(localized: "In"), options: currencies, selection: Binding {
                        code
                    } set: { new in
                        currency = new
                        selected = nil
                    }) { $0 }
                }
            }
        }
        .receiptRow(rule: false, vertical: Theme.Space.xs)
    }

    private func headline(_ period: SpendingPeriod, _ formatter: MoneyFormatter) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            ReceiptCaption(SpendingBars.name(period.start, span))
            AmountText(money: period.total, formatter: formatter, size: .large)
            Text(period.entries.isEmpty ? String(localized: "No hangouts")
                                        : String(localized: "Your share of \(Self.count(period.entries.count))"))
                .font(Theme.Font.callout)
                .foregroundStyle(Theme.Color.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .receiptRow(rule: false, vertical: Theme.Space.s)
    }

    /// Only when there's something to compare.
    @ViewBuilder
    private func kinds(_ period: SpendingPeriod, _ formatter: MoneyFormatter) -> some View {
        let kinds = period.kinds
        if kinds.count > 1 {
            Section {
                ForEach(kinds, id: \.kind) { row in
                    LeaderRow {
                        Label { Text(row.kind.name) } icon: {
                            Image(systemName: row.kind.symbol)
                                .foregroundStyle(Theme.Color.textSecondary)
                                .frame(width: Theme.Size.navMark)
                                .accessibilityHidden(true)
                        }
                        .labelStyle(CompactLabelStyle())
                        .font(Theme.Font.body)
                    } value: {
                        AmountText(money: row.spent, formatter: formatter)
                    }
                    .receiptRow(rule: false, vertical: Theme.Space.s)
                }
            } header: {
                Text("What for").receiptHeader()
            }
        }
    }

    /// With one hangout everyone would have the same amount.
    @ViewBuilder
    private func friends(_ period: SpendingPeriod, _ formatter: MoneyFormatter) -> some View {
        let friends = period.friends
        if period.entries.count > 1 && !friends.isEmpty {
            Section {
                ForEach(showsAllFriends ? friends : Array(friends.prefix(Self.friendsShown)), id: \.person.id) { row in
                    LeaderRow {
                        Text("\(Text(row.person.displayName)) \(Text("(\(row.hangouts))").foregroundStyle(Theme.Color.textSecondary))")
                            .font(Theme.Font.body)
                            .lineLimit(2)
                    } value: {
                        AmountText(money: row.spent, formatter: formatter)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(row.person.displayName), \(formatter.string(row.spent)), \(Self.count(row.hangouts))")
                    .receiptRow(rule: false, vertical: Theme.Space.s)
                }
                if friends.count > Self.friendsShown {
                    Button(showsAllFriends ? "Show fewer" : "Show all \(friends.count)") { showsAllFriends.toggle() }
                        .buttonStyle(.receiptChip())
                        .receiptRow(rule: false, vertical: Theme.Space.xs)
                }
                // A row, not the section's footer: iOS 27 gives those a background and a line of their own.
                Text("Your share of the hangouts each friend was at. They overlap, so they don't add up to the total.")
                    .receiptFooter()
                    .receiptRow(rule: false, vertical: Theme.Space.s)
            } header: {
                Text("Who with").receiptHeader()
            }
        }
    }

    @ViewBuilder
    private func hangoutRows(_ period: SpendingPeriod, _ formatter: MoneyFormatter) -> some View {
        if !period.entries.isEmpty {
            Section {
                ForEach(period.entries) { entry in
                    NavigationLink(value: entry.hangout) {
                        AdaptiveRow {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.hangout.title).font(Theme.Font.headline)
                                ReceiptCaption(entry.hangout.date.formatted(.dateTime.day().month(.abbreviated)))
                            }
                        } trailing: {
                            AmountText(money: entry.spent, formatter: formatter)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    .receiptRow()
                }
            } header: {
                Text("Hangouts").receiptHeader()
            }
        }
    }

    private func note(_ uncounted: Int, explains: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            if explains {
                Text("This is your own share, whoever paid the bill. Shares you covered for friends count, unless they owe you for them.")
            }
            if uncounted > 0 {
                Label(uncounted == 1 ? String(localized: "1 hangout needs attention and isn't counted.")
                                     : String(localized: "\(uncounted) hangouts need attention and aren't counted."),
                      systemImage: "exclamationmark.triangle")
                    .foregroundStyle(Theme.Color.negative)
            }
        }
        .receiptFooter()
        .receiptRow(rule: false)
    }

    private static func count(_ hangouts: Int) -> String {
        hangouts == 1 ? String(localized: "1 hangout") : String(localized: "\(hangouts) hangouts")
    }
}

/// A bar for each month or year. Tap one to see it; swipe for older ones.
struct SpendingBars: View {
    let periods: [SpendingPeriod]
    let span: SpendingPeriod.Span
    let formatter: MoneyFormatter
    let selected: Date
    let select: (Date) -> Void

    @ScaledMetric(relativeTo: .caption) private var slot = Theme.Size.barSlot

    var body: some View {
        let most = periods.map(\.total.minor).max() ?? 0
        ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .bottom, spacing: 0) {
                    ForEach(periods) { period in
                        let isOn = period.start == selected
                        Button { select(period.start) } label: {
                            VStack(spacing: Theme.Space.xs) {
                                UnevenRoundedRectangle(topLeadingRadius: Theme.Radius.bar, topTrailingRadius: Theme.Radius.bar)
                                    .fill(isOn ? Theme.Color.textPrimary : Theme.Color.bar)
                                    .frame(width: Theme.Size.bar, height: height(period.total.minor, most: most))
                                    .frame(height: Theme.Size.barChart, alignment: .bottom)
                                Rectangle()
                                    .fill(Theme.Color.separator)
                                    .frame(height: Theme.Stroke.rule)
                                Text(shortName(period.start))
                                    .font(Theme.Font.label)
                                    .foregroundStyle(isOn ? Theme.Color.textPrimary : Theme.Color.textSecondary)
                                    .fontWeight(isOn ? .bold : nil)
                                    .lineLimit(1)
                                    .fixedSize()
                            }
                            .frame(width: slot)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Self.name(period.start, span))
                        .accessibilityValue(formatter.string(period.total))
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
                .padding(.horizontal, Theme.Space.m)
            }
            .defaultScrollAnchor(.trailing)
            .fixedSize(horizontal: false, vertical: true)
            // Opens on the chosen bar, which can be long ago.
            .onAppear { scroll.scrollTo(selected, anchor: .center) }
        }
    }

    /// Anything spent is at least a sliver, so it doesn't look like nothing.
    private func height(_ minor: Int64, most: Int64) -> CGFloat {
        guard minor > 0, most > 0 else { return 0 }
        return max(Theme.Space.xs, Theme.Size.barChart * CGFloat(Double(minor) / Double(most)))
    }

    /// "Dec". January says which year it starts.
    private func shortName(_ date: Date) -> String {
        if span == .year || Calendar.current.component(.month, from: date) == 1 { return date.formatted(.dateTime.year()) }
        return date.formatted(.dateTime.month(.abbreviated))
    }

    static func name(_ date: Date, _ span: SpendingPeriod.Span) -> String {
        span == .year ? date.formatted(.dateTime.year()) : date.formatted(.dateTime.month(.wide).year())
    }
}

/// Opens Spending from the home page.
struct SpendingToolbarItem: ToolbarContent {
    let open: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button("Spending", systemImage: "chart.bar", action: open)
        }
    }
}

#Preview {
    let (services, container) = AppServices.preview { people, hangouts in
        let me = try people.ensureMe()
        let ana = try people.add(name: "Ana")
        for (month, title) in ["Dinner", "Movie", "Beach", "Coffee"].enumerated() {
            let date = Calendar.current.date(byAdding: .month, value: -month, to: .now)!
            let hangout = try hangouts.create(title: title, date: date, people: [me, ana])
            try hangouts.save(ExpenseDraft(id: UUID(), title: title, total: .init(minor: 90_000 + Int64(month) * 40_000),
                                           payerID: me.id, participantIDs: Set(hangout.memberIDs)), in: hangout)
        }
    }
    NavigationStack { SpendingView() }
        .environment(services)
        .modelContainer(container)
}
