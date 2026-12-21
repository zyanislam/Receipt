import Foundation
import SplitKit

/// Total = subtotal + tax + tip, with tax and tip both a percentage of the subtotal.
enum BillCalculator {
    struct Inputs: Equatable, Sendable {
        var subtotal: Money
        /// 1250 = 12.5%.
        var taxBasisPoints: Int
        var tipBasisPoints: Int

        var total: Money { BillCalculator.total(self) }
    }

    /// Rounded half up to the minor unit.
    static func total(_ inputs: Inputs) -> Money {
        let percent = Int128(inputs.taxBasisPoints) + Int128(inputs.tipBasisPoints)
        let added = (Int128(inputs.subtotal.minor) * percent * 2 + 10_000) / 20_000
        return inputs.subtotal + Money(minor: Int64(added))
    }

    /// "12.5" → 1250, "" → 0. Nil if it isn't a number from 0 to 1000%.
    static func basisPoints(from text: String, locale: Locale = .current) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "%", with: "")
        guard !trimmed.isEmpty else { return 0 }
        guard let value = try? Decimal(trimmed, format: Decimal.FormatStyle(locale: locale)),
              value >= 0, value <= 1000,
              let points = Money(decimal: value, exponent: 2)
        else { return nil }
        return Int(points.minor)
    }

    /// 1250 → "12.5".
    static func percentText(_ basisPoints: Int, locale: Locale = .current) -> String {
        Money(minor: Int64(basisPoints)).decimal(exponent: 2)
            .formatted(.number.locale(locale).grouping(.never).precision(.fractionLength(0...2)))
    }
}
