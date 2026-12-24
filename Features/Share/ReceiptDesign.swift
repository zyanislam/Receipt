import Foundation

/// How a shared receipt is drawn. The words belong to the design as much as its colours do.
enum ReceiptDesign: String, CaseIterable, Identifiable, Sendable {
    case classic, bistro, ticket, cherry, pop, diner, boarding, arcade, gazette, midnight

    var id: String { rawValue }

    var name: String {
        switch self {
        case .classic: String(localized: "Classic")
        case .bistro: String(localized: "Bistro")
        case .cherry: String(localized: "Cherry")
        case .ticket: String(localized: "Ticket")
        case .pop: String(localized: "Pop")
        case .diner: String(localized: "Diner")
        case .boarding: String(localized: "Boarding")
        case .arcade: String(localized: "Arcade")
        case .gazette: String(localized: "Gazette")
        case .midnight: String(localized: "Midnight")
        }
    }

    struct Words: Equatable {
        var items, total, shares, toPay, settled, goodbye: String
    }

    var words: Words {
        switch self {
        case .classic, .midnight:
            Words(items: String(localized: "Items"), total: String(localized: "Total"), shares: String(localized: "Shares"),
                  toPay: String(localized: "To pay"), settled: String(localized: "Everyone's square ✓"), goodbye: String(localized: "* Thank you *"))
        case .bistro:
            Words(items: String(localized: "Item"), total: String(localized: "Total"), shares: String(localized: "Around the table"),
                  toPay: String(localized: "To pay"), settled: String(localized: "Everyone's square ✓"), goodbye: String(localized: "Eat well. Come back hungry."))
        case .cherry:
            Words(items: String(localized: "Item"), total: String(localized: "Total"), shares: String(localized: "Shares"),
                  toPay: String(localized: "To pay"), settled: String(localized: "Everyone's square ✓"), goodbye: String(localized: "Thank you for tonight"))
        case .ticket:
            Words(items: String(localized: "What we had"), total: String(localized: "Amount"), shares: String(localized: "Shares"),
                  toPay: String(localized: "To pay"), settled: String(localized: "Everyone's square ✓"), goodbye: String(localized: "Admit everyone"))
        case .pop:
            Words(items: String(localized: "The damage"), total: String(localized: "All in"), shares: String(localized: "Who's in"),
                  toPay: String(localized: "Pay up"), settled: String(localized: "All paid up!"), goodbye: String(localized: "Same time next week?"))
        case .diner:
            Words(items: String(localized: "Order"), total: String(localized: "Total"), shares: String(localized: "Split"),
                  toPay: String(localized: "To pay"), settled: String(localized: "Paid in full!"), goodbye: String(localized: "Thank you, come again!"))
        case .boarding:
            Words(items: String(localized: "Stops"), total: String(localized: "Fare"), shares: String(localized: "Passengers"),
                  toPay: String(localized: "Transfers"), settled: String(localized: "Landed. All square."), goodbye: String(localized: "Thanks for flying with friends"))
        case .arcade:
            Words(items: String(localized: "Levels"), total: String(localized: "Final score"), shares: String(localized: "Players"),
                  toPay: String(localized: "Insert coin"), settled: String(localized: "You win! All square"), goodbye: String(localized: "Play again?"))
        case .gazette:
            Words(items: String(localized: "The bill"), total: String(localized: "In all"), shares: String(localized: "Who pays what"),
                  toPay: String(localized: "Still to settle"), settled: String(localized: "All debts settled"), goodbye: String(localized: "Weather: good company"))
        }
    }
}

/// What the picture is for.
enum ReceiptFormat: CaseIterable, Sendable {
    /// Everything, for the friends who were there.
    case receipt
    /// Upright and full screen, for a story. Anyone may see it, so no names and nobody's debts.
    case story

    var name: String {
        switch self {
        case .receipt: String(localized: "Full receipt")
        case .story: String(localized: "Story")
        }
    }
}
