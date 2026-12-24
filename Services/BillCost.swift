import Foundation
import SplitKit

/// What a bill came to in the hangout's currency, while it's being typed. The rate and the cost follow each other:
/// type either one. See docs/SPLIT_RULES.md §12.
struct BillCost: Equatable {
    let homeCode: String
    let locale: Locale
    private(set) var currencyCode: String
    /// "1.12": what one unit of the bill's currency is worth here.
    private(set) var rateText = ""
    private(set) var costText = ""
    private var bill: Money?
    private var rate: ExchangeRate?
    /// What the bank charged is a fact: a different bill then means a different rate.
    private var costIsTyped = false

    init(home: MoneyFormatter) {
        homeCode = home.currencyCode
        locale = home.locale
        currencyCode = home.currencyCode
    }

    /// A saved bill. Changing it keeps the rate it had.
    init(home: MoneyFormatter, bill saved: ForeignBill?, cost: Money) {
        self.init(home: home)
        guard let saved else {
            bill = cost
            return
        }
        currencyCode = saved.currencyCode
        bill = saved.total
        costText = home.editingString(cost)
        setRate(implied)
    }

    /// What it's converted at right now.
    var exchangeRate: ExchangeRate? { rate }

    var isForeign: Bool { currencyCode != homeCode }
    var home: MoneyFormatter { MoneyFormatter(currencyCode: homeCode, locale: locale) }
    /// For amounts on the bill itself.
    var formatter: MoneyFormatter { MoneyFormatter(currencyCode: currencyCode, locale: locale) }

    /// In the hangout's currency. Nil until it's known, so nothing is ever converted by guessing.
    var cost: Money? {
        guard isForeign else { return bill }
        return bill == nil ? nil : home.money(from: costText).flatMap { $0.isPositive ? $0 : nil }
    }

    /// What to save next to the cost. Nil for a bill in the hangout's own currency.
    var foreignBill: ForeignBill? { isForeign ? bill.map { ForeignBill(currencyCode: currencyCode, total: $0) } : nil }

    /// - Parameters:
    ///   - rate: what this currency was last worth here, to start from.
    ///   - bill: the same digits, read as the new currency.
    mutating func setCurrency(_ code: String, rate remembered: ExchangeRate?, bill: Money?) {
        guard code != currencyCode else { return }
        currencyCode = code
        self.bill = bill
        costIsTyped = false
        setRate(isForeign ? remembered : nil)
        followRate()
    }

    mutating func setBill(_ money: Money?) {
        guard money != bill else { return }
        bill = money
        guard isForeign else { return }
        if costIsTyped { setRate(implied) } else { followRate() }
    }

    mutating func typeRate(_ text: String) {
        guard text != rateText else { return }
        rateText = text
        costIsTyped = false
        rate = (try? Decimal(text.trimmingCharacters(in: .whitespacesAndNewlines), format: Decimal.FormatStyle(locale: locale))).flatMap(ExchangeRate.init)
        followRate()
    }

    mutating func typeCost(_ text: String) {
        guard text != costText else { return }
        costText = text
        costIsTyped = true
        setRate(implied)
    }

    private var implied: ExchangeRate? {
        guard let bill, let cost else { return nil }
        return ExchangeRate(bill: bill, billExponent: formatter.exponent, cost: cost, costExponent: home.exponent)
    }

    private mutating func setRate(_ new: ExchangeRate?) {
        rate = new
        rateText = new?.value.formatted(.number.locale(locale).grouping(.never).precision(.significantDigits(1...6))) ?? ""
    }

    private mutating func followRate() {
        let cost = bill.flatMap { rate?.cost(of: $0, billExponent: formatter.exponent, costExponent: home.exponent) }
        costText = cost.map(home.editingString) ?? ""
    }
}
