import Foundation
import SplitKit
import Testing
@testable import Kitty

@Suite("Spoken text")
struct SpokenTextTests {
    let usd = MoneyFormatter(currencyCode: "USD", locale: Locale(identifier: "en_US"))

    @Test func signsBecomeWords() {
        #expect(SpokenText.yourNet(Money(minor: 600), usd) == "You're owed $6.00")
        #expect(SpokenText.yourNet(Money(minor: -250), usd) == "You owe $2.50")
        #expect(SpokenText.yourNet(.zero, usd) == nil)
        #expect(SpokenText.memberNet(Money(minor: 600), usd) == "Gets back $6.00")
        #expect(SpokenText.memberNet(Money(minor: -600), usd) == "Owes $6.00")
        #expect(SpokenText.memberNet(.zero, usd) == nil)
    }

    @Test func boxesAndArrowsBecomeWords() {
        #expect(SpokenText.paidCount(paid: 1, of: 3) == "1 of 3 paid")
        #expect(SpokenText.transfer(from: "Rafi", to: "you", amount: Money(minor: 400), formatter: usd)
                == "Rafi pays you $4.00")
        #expect(SpokenText.transfer(from: "Rafi", to: "Ana", amount: Money(minor: 400), formatter: usd, done: true)
                == "Rafi paid Ana $4.00")
        #expect(SpokenText.partlyPaid(Money(minor: 100), left: Money(minor: 300), formatter: usd)
                == "$1.00 paid, $3.00 left")
    }
}
