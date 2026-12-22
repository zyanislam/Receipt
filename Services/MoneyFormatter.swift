import Foundation
import SplitKit

/// Money ↔ text for one currency. The only place amounts become strings.
struct MoneyFormatter {
    let currencyCode: String
    let locale: Locale

    init(currencyCode: String, locale: Locale = .current) {
        self.currencyCode = currencyCode
        self.locale = locale
    }

    /// Digits after the decimal point for this currency (2 for USD/BDT, 0 for JPY).
    var exponent: Int {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currencyCode
        formatter.locale = locale
        return formatter.maximumFractionDigits
    }

    /// "৳1,250", "$12.50". Whole amounts leave out the ".00".
    func string(_ money: Money) -> String {
        let exponent = exponent
        let unit = (0..<exponent).reduce(Int64(1)) { value, _ in value * 10 }
        let digits = money.minor.isMultiple(of: unit) ? 0 : exponent
        return money.decimal(exponent: exponent).formatted(
            .currency(code: currencyCode).locale(locale).precision(.fractionLength(digits))
        )
    }

    /// Plain number for editing: "1250.5".
    func editingString(_ money: Money) -> String {
        money.decimal(exponent: exponent).formatted(
            .number.locale(locale).grouping(.never).precision(.fractionLength(0...exponent))
        )
    }

    /// Parses what someone typed ("1,250.50", "1250", "$12.5"). Nil if it isn't a number.
    func money(from text: String) -> Money? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let currencyStyle = Decimal.FormatStyle.Currency(code: currencyCode, locale: locale)
        let numberStyle = Decimal.FormatStyle(locale: locale)
        guard let value = (try? Decimal(trimmed, format: currencyStyle))
            ?? (try? Decimal(trimmed, format: numberStyle))
        else { return nil }
        return Money(decimal: value, exponent: exponent)
    }
}
