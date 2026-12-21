import SplitKit
import SwiftUI

/// An amount of money, always in monospaced digits.
struct AmountText: View {
    enum Tone {
        case neutral, positive, negative, muted
    }

    enum Size {
        case regular, large
    }

    let money: Money
    let formatter: MoneyFormatter
    var tone: Tone = .neutral
    var size: Size = .regular

    var body: some View {
        Text(formatter.string(money))
            .font(size == .large ? Theme.Font.amountLarge : Theme.Font.amount)
            .foregroundStyle(color)
            .contentTransition(.numericText())
    }

    private var color: Color {
        switch tone {
        case .neutral: Theme.Color.textPrimary
        case .positive: Theme.Color.positive
        case .negative: Theme.Color.negative
        case .muted: Theme.Color.textSecondary
        }
    }
}
