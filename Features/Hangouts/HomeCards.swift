import SplitKit
import SwiftUI

/// A strip of ink-black receipt paper, torn at both ends. In dark mode the paper is white.
struct TornSlip<Content: View>: View {
    /// Read out in one go. Off when there's something in it to tap.
    var isOneElement = true
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) { content }
            .foregroundStyle(Theme.Color.slipText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.Space.m + 4)
            .padding(.vertical, Theme.Space.l)
            .background(Theme.Color.slip, in: TornPaper())
            .accessibilityElement(children: isOneElement ? .combine : .contain)
    }
}

/// A hangout's picture on a grey tile.
struct KindTile: View {
    let kind: HangoutKind
    var isFaded = false

    var body: some View {
        Image(systemName: kind.symbol)
            .font(Theme.Font.checkBox)
            .foregroundStyle(isFaded ? Theme.Color.textSecondary : Theme.Color.textPrimary)
            .frame(width: Theme.Size.tile, height: Theme.Size.tile)
            .background(Theme.Color.quiet, in: RoundedRectangle(cornerRadius: Theme.Radius.tile))
            .accessibilityHidden(true)
    }
}

/// A friend and an amount, small enough for a row of them.
struct PersonCapsule: View {
    let person: Person
    let amount: String
    var color = Theme.Color.textSecondary

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            PersonAvatar(person: person, size: Theme.Size.avatarLarge)
            VStack(alignment: .leading, spacing: 1) {
                Text(person.name)
                    .font(Theme.Font.callout)
                    .foregroundStyle(Theme.Color.textPrimary)
                Text(amount)
                    .font(Theme.Font.label)
                    .foregroundStyle(color)
            }
        }
        .lineLimit(1)
        .padding(Theme.Space.s)
        .padding(.trailing, Theme.Space.s)
        .background(Theme.Color.card, in: Capsule())
    }
}

/// What you're owed and what you owe, on a strip of ink-black receipt paper. Every currency gets a line of its own.
struct BalanceSlip: View {
    let owedToMe: Amounts
    let iOwe: Amounts

    @Environment(\.dynamicTypeSize) private var typeSize

    private var hasSeveral: Bool { max(owedToMe.byCurrency.count, iOwe.byCurrency.count) > 1 }

    var body: some View {
        TornSlip {
            if owedToMe.isZero && iOwe.isZero {
                Label("All square", systemImage: "checkmark.circle.fill")
                    .font(Theme.Font.title)
                Text("Nobody owes anyone anything.")
                    .font(Theme.Font.body)
                    .foregroundStyle(Theme.Color.slipSecondary)
            } else if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    column(owed, hasSeveral ? Theme.Font.amountLarge : Theme.Font.amountHero)
                    column(owe, Theme.Font.amountLarge)
                }
            } else {
                // The first one with room for every amount in full.
                ViewThatFits(in: .horizontal) {
                    if !hasSeveral { sideBySide(Theme.Font.amountHero, alignment: .bottom) }
                    sideBySide(Theme.Font.amountLarge, alignment: .top)
                    VStack(spacing: Theme.Space.m) {
                        row(owed)
                        row(owe)
                    }
                }
            }
        }
    }

    private struct Side {
        let title: LocalizedStringKey
        let lines: [String]
        let color: Color
    }

    private var owed: Side { side("Owed to you", owedToMe, Theme.Color.slipPositive) }
    private var owe: Side { side("You owe", iOwe, Theme.Color.slipNegative) }

    private func side(_ title: LocalizedStringKey, _ amounts: Amounts, _ color: Color) -> Side {
        Side(title: title, lines: amounts.isZero ? ["0"] : amounts.lines(), color: amounts.isZero ? Theme.Color.slipSecondary : color)
    }

    private func sideBySide(_ font: Font, alignment: VerticalAlignment) -> some View {
        HStack(alignment: alignment, spacing: 0) {
            column(owed, font)
            Spacer(minLength: Theme.Space.s)
            column(owe, Theme.Font.amountLarge)
        }
    }

    private func column(_ side: Side, _ font: Font) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            title(side)
            amounts(side, font)
        }
    }

    /// Like a line on a receipt: what it is on the left, how much on the right.
    private func row(_ side: Side) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
            title(side).fixedSize()
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: Theme.Space.xs) { amounts(side, Theme.Font.amountLarge) }
        }
    }

    private func title(_ side: Side) -> some View {
        Text(side.title)
            .font(Theme.Font.label)
            .tracking(Theme.Tracking.label)
            .textCase(.uppercase)
            .foregroundStyle(Theme.Color.slipSecondary)
    }

    private func amounts(_ side: Side, _ font: Font) -> some View {
        ForEach(side.lines, id: \.self) { line in
            Text(line)
                .font(font)
                .foregroundStyle(side.color)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
    }
}

/// Everyone with something open between you, one tap from their page.
struct PeopleStrip: View {
    let rows: [(person: Person, amount: Amounts, owesYou: Bool)]
    let open: (Person) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Theme.Space.s) {
                ForEach(rows.indices, id: \.self) { index in
                    let row = rows[index]
                    Button { open(row.person) } label: {
                        PersonCapsule(person: row.person, amount: row.amount.formatted(),
                                      color: row.owesYou ? Theme.Color.positive : Theme.Color.negative)
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel(row.owesYou ? "\(row.person.name) owes you \(row.amount.formatted())"
                                                    : "You owe \(row.person.name) \(row.amount.formatted())")
                }
            }
            .padding(.horizontal, Theme.Space.m)
        }
    }
}

/// One hangout: its picture, who came, and where things stand.
struct HangoutCard: View {
    let hangout: Hangout
    let status: HangoutStatus
    /// Payments here waiting for your answer.
    var toConfirm = 0

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let kind = HangoutKind(title: hangout.title, expenses: hangout.orderedExpenses.map(\.title))
        let stacks = typeSize.isAccessibilitySize
        let top = stacks ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s))
                         : AnyLayout(HStackLayout(spacing: Theme.Space.s + 4))
        VStack(alignment: .leading, spacing: Theme.Space.s + 6) {
            top {
                KindTile(kind: kind, isFaded: status.isSettled)
                VStack(alignment: .leading, spacing: 3) {
                    Text(hangout.title)
                        .font(Theme.Font.headline)
                        .foregroundStyle(status.isSettled ? Theme.Color.textSecondary : Theme.Color.textPrimary)
                        .lineLimit(stacks ? 3 : 1)
                    ReceiptCaption(subtitle, color: status.hasError ? Theme.Color.negative : Theme.Color.textSecondary)
                }
                if !stacks { Spacer(minLength: 0) }
                AmountText(money: status.total, formatter: hangout.formatter, tone: status.isSettled ? .muted : .neutral)
            }
            AdaptiveRow(alignment: .center) {
                AvatarStack(people: hangout.orderedPeople.filter { !$0.isMe }, limit: 4)
            } trailing: {
                pill
            }
        }
        .padding(Theme.Space.m)
        .background(Theme.Color.card, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
        .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    @ViewBuilder
    private var pill: some View {
        if toConfirm > 0 {
            StatusPill(text: String(localized: "\(toConfirm) to confirm"), symbol: "bell.fill",
                       color: Theme.Color.onAttention, background: Theme.Color.attention)
        } else if status.isSettled {
            Label("All square", systemImage: "checkmark")
                .labelStyle(CompactLabelStyle())
                .font(Theme.Font.pill)
                .foregroundStyle(Theme.Color.textSecondary)
        } else if let mine = SpokenText.yourNet(status.mine, hangout.formatter), !status.mine.isZero {
            Text(mine)
                .font(Theme.Font.pill)
                .foregroundStyle(status.mine.isPositive ? Theme.Color.positive : Theme.Color.negative)
        }
    }

    private var subtitle: String {
        let date = hangout.date.formatted(.dateTime.day().month(.abbreviated))
        if status.hasError { return String(localized: "\(date) · Needs attention") }
        if !status.hasExpenses { return String(localized: "\(date) · No expenses yet") }
        if status.isSettled || status.owing == 0 { return date }
        return String(localized: "\(date) · \(status.paid)/\(status.owing) paid")
    }

    /// "Dinner, $64.00, 21 Dec, 1 of 3 paid, You're owed $6.00".
    private var spoken: String {
        let date = hangout.date.formatted(.dateTime.day().month(.wide))
        var parts = [hangout.title, hangout.formatter.string(status.total), date]
        if status.hasError {
            parts.append(String(localized: "Needs attention"))
        } else if !status.hasExpenses {
            parts.append(String(localized: "No expenses yet"))
        } else if status.isSettled {
            parts.append(String(localized: "Settled"))
        } else {
            if toConfirm > 0 { parts.append(String(localized: "\(toConfirm) to confirm")) }
            parts.append(SpokenText.paidCount(paid: status.paid, of: status.owing))
            if let mine = SpokenText.yourNet(status.mine, hangout.formatter) { parts.append(mine) }
        }
        return parts.joined(separator: ", ")
    }
}
