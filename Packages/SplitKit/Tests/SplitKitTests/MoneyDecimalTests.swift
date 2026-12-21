import Foundation
import Testing
@testable import SplitKit

@Suite("Money ↔ Decimal")
struct MoneyDecimalTests {
    @Test(arguments: [
        ("12.5", 2, Int64(1250)),
        ("1250", 2, Int64(125_000)),
        ("0.005", 2, Int64(1)),
        ("0.004", 2, Int64(0)),
        ("-3.335", 2, Int64(-334)),
        ("1500", 0, Int64(1500)),
        ("1500.6", 0, Int64(1501)),
    ])
    func toMinorUnits(text: String, exponent: Int, minor: Int64) throws {
        let decimal = try #require(Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")))
        #expect(Money(decimal: decimal, exponent: exponent) == Money(minor: minor))
    }

    @Test func roundTrip() {
        let money = Money(minor: 123_456)
        #expect(money.decimal(exponent: 2) == Decimal(string: "1234.56", locale: Locale(identifier: "en_US_POSIX")))
        #expect(Money(decimal: money.decimal(exponent: 2), exponent: 2) == money)
    }

    @Test func outOfRange() {
        let huge = Decimal(string: "99999999999999999999")!
        #expect(Money(decimal: huge, exponent: 2) == nil)
        #expect(Money(decimal: .nan, exponent: 2) == nil)
    }
}
