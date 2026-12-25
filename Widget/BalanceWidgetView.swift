import SwiftUI

/// The home page's balance slip, small. Only what's open is shown, so there's never a "0".
struct BalanceWidgetView: View {
    let balance: WidgetBalance

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch balance.state {
            case .open:
                if !balance.owedToYou.isEmpty { amount("Owed to you", balance.owedToYou, Theme.Color.slipPositive) }
                if !balance.owedToYou.isEmpty && !balance.youOwe.isEmpty { Spacer(minLength: Theme.Space.s) }
                if !balance.youOwe.isEmpty { amount("You owe", balance.youOwe, Theme.Color.slipNegative) }
            case .square: message("checkmark.circle.fill", "All square")
            case .empty: message("receipt", "Nothing to split yet")
            case .hidden: message("lock.fill", "Open Receipt to see your balance")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func amount(_ title: LocalizedStringKey, _ lines: [String], _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(title)
                .font(Theme.Font.label)
                .tracking(Theme.Tracking.label)
                .textCase(.uppercase)
                .foregroundStyle(Theme.Color.slipSecondary)
            ForEach(lines, id: \.self) { line in
                Text(line)
                    .font(lines.count > 1 ? Theme.Font.amount : Theme.Font.amountLarge)
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
        }
        // Where iOS shows widgets on a locked iPhone, it blanks these.
        .privacySensitive()
    }

    private func message(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Image(systemName: symbol)
                .font(Theme.Font.title)
                .accessibilityHidden(true)
            Text(text)
                .font(Theme.Font.headline)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(Theme.Color.slipText)
    }
}
