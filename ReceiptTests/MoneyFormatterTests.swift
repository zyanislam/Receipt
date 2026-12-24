import Foundation
import SplitKit
import Testing
@testable import Receipt

@Suite("MoneyFormatter")
struct MoneyFormatterTests {
    let usd = MoneyFormatter(currencyCode: "USD", locale: Locale(identifier: "en_US"))
    let jpy = MoneyFormatter(currencyCode: "JPY", locale: Locale(identifier: "en_US"))

    @Test func exponents() {
        #expect(usd.exponent == 2)
        #expect(jpy.exponent == 0)
    }

    @Test func formatting() {
        #expect(usd.string(Money(minor: 125_050)) == "$1,250.50")
        #expect(jpy.string(Money(minor: 1500)) == "¥1,500")
        #expect(usd.string(Money(minor: 125_000)) == "$1,250", "whole amounts drop the cents")
        #expect(usd.string(Money(minor: 125_001)) == "$1,250.01")
        #expect(usd.string(Money(minor: -5)) == "-$0.05")
        #expect(usd.editingString(Money(minor: 125_050)) == "1250.5")
    }

    @Test(arguments: [
        ("1,250.50", Int64(125_050)),
        ("1250", Int64(125_000)),
        ("$12.5", Int64(1250)),
        (" 0.99 ", Int64(99)),
    ])
    func parsing(text: String, minor: Int64) {
        #expect(usd.money(from: text) == Money(minor: minor))
    }

    @Test func rejectsNonNumbers() {
        #expect(usd.money(from: "") == nil)
        #expect(usd.money(from: "abc") == nil)
    }
}
