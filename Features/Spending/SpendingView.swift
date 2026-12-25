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
    @State private var lookingBack: YearSummary?
    /// Goes to a hangout or a friend.
    private let open: (SpendingLink) -> Void

    /// Previews can start on another month, year or currency.
    init(span: SpendingPeriod.Span = .month, currency: String? = nil, selected: Date? = nil, open: @escaping (SpendingLink) -> Void = { _ in }) {
        _span = State(initialValue: span)
        _currency = State(initialValue: currency)
        _selected = State(initialValue: selected)
        self.open = open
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
                slip(period, periods, code, formatter)
                lookBack(period)
                kinds(period, formatter)
                friends(period, formatter)
                hangoutRows(period, formatter)
                note(spending.uncounted)
            } else {
                TornSlip {
                    Text("Nothing spent yet").font(Theme.Font.title)
                    Text("Add an expense to a hangout and your share shows up here.")
                        .font(Theme.Font.body)
                        .foregroundStyle(Theme.Color.slipSecondary)
                }
                .receiptRow(rule: false)
                note(spending.uncounted, explains: false)
            }
        }
        .receiptList(paper: Theme.Color.surface)
        .navigationTitle("Spending")
        .navigationBarTitleDisplayMode(.large)
        .sheet(isPresented: Binding(get: { lookingBack != nil }, set: { if !$0 { lookingBack = nil } })) {
            if let lookingBack { YearView(summary: lookingBack) }
        }
        .animation(.snappy, value: selected)
        .sensoryFeedback(.selection, trigger: selected)
    }

    private func choices(_ currencies: [String], _ code: String) -> some View {
        ChipRow {
            ForEach(SpendingPeriod.Span.allCases, id: \.self) { option in
                chip(option.label, isOn: option == span) { span = option }
            }
            if currencies.count > 1 {
                Rectangle().fill(Theme.Color.separator).frame(width: Theme.Stroke.rule, height: Theme.Size.navMark)
                ForEach(currencies, id: \.self) { option in
                    chip(option, isOn: option == code) { currency = option }
                }
            }
        }
        .receiptRow(rule: false, vertical: 0)
    }

    /// A whole year can be looked back on at any time.
    @ViewBuilder
    private func lookBack(_ period: SpendingPeriod) -> some View {
        if span == .year, let summary = services.year.summary(of: Calendar.current.component(.year, from: period.start)) {
            Button("\(String(summary.year)) in receipts", systemImage: "rectangle.stack") { lookingBack = summary }
                .buttonStyle(.receiptChip())
                .receiptRow(rule: false, vertical: 0)
        }
    }

    private func chip(_ title: String, isOn: Bool, pick: @escaping () -> Void) -> some View {
        Button(title) {
            pick()
            selected = nil
        }
        .buttonStyle(.receiptChip(isOn: isOn))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// The total and the bars on the same black slip as your balance on the home page.
    private func slip(_ period: SpendingPeriod, _ periods: [SpendingPeriod], _ code: String, _ formatter: MoneyFormatter) -> some View {
        TornSlip(isOneElement: false) {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                ReceiptCaption(SpendingBars.name(period.start, span), color: Theme.Color.slipSecondary)
                Text(formatter.string(period.total))
                    .font(Theme.Font.amountHero)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText(value: Double(period.total.minor)))
                Text(period.entries.isEmpty ? String(localized: "No hangouts")
                                            : String(localized: "Your share of \(Self.count(period.entries.count))"))
                    .font(Theme.Font.callout)
                    .foregroundStyle(Theme.Color.slipSecondary)
            }
            .accessibilityElement(children: .combine)
            if periods.count > 1 {
                SpendingBars(periods: periods, span: span, formatter: formatter, selected: period.start) { selected = $0 }
                    // Opens on the chosen bar again.
                    .id("\(span)-\(code)")
                    .padding(.top, Theme.Space.s)
                    // The bars run off the edge of the paper, so you see there are more.
                    .padding(.horizontal, -(Theme.Space.m + 4))
            }
        }
        .receiptRow(rule: false, vertical: Theme.Space.s)
    }

    /// Only when there's something to compare.
    @ViewBuilder
    private func kinds(_ period: SpendingPeriod, _ formatter: MoneyFormatter) -> some View {
        let kinds = period.kinds
        if kinds.count > 1 {
            Section {
                VStack(spacing: Theme.Space.m) {
                    ForEach(kinds, id: \.kind) { row in
                        HStack(spacing: Theme.Space.s + 4) {
                            KindTile(kind: row.kind)
                            VStack(alignment: .leading, spacing: Theme.Space.xs + 2) {
                                AdaptiveRow {
                                    Text(row.kind.name).font(Theme.Font.headline).foregroundStyle(Theme.Color.textPrimary)
                                } trailing: {
                                    AmountText(money: row.spent, formatter: formatter)
                                }
                                ShareBar(fraction: period.total.isPositive ? Double(row.spent.minor) / Double(period.total.minor) : 0)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(Theme.Space.m)
                .background(Theme.Color.card, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
                .receiptRow(rule: false, vertical: Theme.Space.xs)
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
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Space.s) {
                        ForEach(friends, id: \.person.id) { row in
                            Button { open(.person(row.person)) } label: {
                                PersonCapsule(person: row.person, amount: formatter.string(row.spent))
                            }
                            .buttonStyle(.plain)
                            .accessibilityElement(children: .ignore)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityLabel("\(row.person.displayName), \(formatter.string(row.spent)), \(Self.count(row.hangouts))")
                        }
                    }
                    .padding(.horizontal, Theme.Space.m)
                }
                .receiptRow(rule: false, vertical: Theme.Space.xs, horizontal: 0)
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
                    Button { open(.hangout(entry.hangout)) } label: {
                        HStack(spacing: Theme.Space.s + 4) {
                            KindTile(kind: HangoutKind(title: entry.hangout.title, expenses: entry.hangout.orderedExpenses.map(\.title)))
                            AdaptiveRow(alignment: .center) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(entry.hangout.title).font(Theme.Font.headline).foregroundStyle(Theme.Color.textPrimary).lineLimit(2)
                                    ReceiptCaption(entry.hangout.date.formatted(.dateTime.day().month(.abbreviated)))
                                }
                            } trailing: {
                                AmountText(money: entry.spent, formatter: formatter)
                            }
                        }
                        .padding(Theme.Space.m)
                        .background(Theme.Color.card, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
                        .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
                        .accessibilityElement(children: .combine)
                    }
                    .buttonStyle(.plain)
                    .receiptRow(rule: false, vertical: Theme.Space.xs)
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

/// Where a row on the Spending page leads.
enum SpendingLink {
    case hangout(Hangout), person(Person)
}

/// How much of the total something was, as a thin line of ink.
private struct ShareBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { space in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.Color.track)
                Capsule().fill(Theme.Color.textPrimary).frame(width: max(Theme.Size.shareBar, space.size.width * min(max(fraction, 0), 1)))
            }
        }
        .frame(height: Theme.Size.shareBar)
        .accessibilityHidden(true)
    }
}

/// A bar for each month or year, on the black slip. Tap one to see it; swipe for older ones.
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
                                    .fill(isOn ? Theme.Color.slipText : Theme.Color.slipBar)
                                    .frame(width: Theme.Size.bar, height: height(period.total.minor, most: most))
                                    .frame(height: Theme.Size.barChart, alignment: .bottom)
                                Rectangle()
                                    .fill(Theme.Color.slipBar)
                                    .frame(height: Theme.Stroke.rule)
                                Text(shortName(period.start))
                                    .font(Theme.Font.label)
                                    .foregroundStyle(isOn ? Theme.Color.slipText : Theme.Color.slipSecondary)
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
                .padding(.horizontal, Theme.Space.s)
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
