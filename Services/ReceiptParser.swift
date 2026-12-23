import CoreGraphics
import Foundation
import SplitKit

/// A piece of text found in a photo, and where: 0...1 from the top left.
struct TextLine: Equatable, Sendable {
    var text: String
    var box: CGRect
}

/// What a receipt says, as far as it could be read.
struct ScannedReceipt: Equatable, Sendable {
    struct Item: Equatable, Sendable {
        var title: String
        /// For the whole line: "2 Burger 10.00" is 10.
        var amount: Money
    }

    var merchant: String?
    var items: [Item] = []
    var subtotal: Money?
    var tax: Money?
    /// Tip and service charge.
    var tip: Money?
    /// Positive.
    var discount: Money?
    /// What was paid. Worked out from the rest when it isn't printed.
    var total: Money?

    var itemsTotal: Money { items.map(\.amount).sum() }

    /// How far the items are from what the receipt says they should add up to: positive when some are missing.
    var missing: Money {
        let printed = subtotal ?? total.map { $0 - (tax ?? .zero) - (tip ?? .zero) + (discount ?? .zero) }
        return printed.map { $0 - itemsTotal } ?? .zero
    }
}

/// Makes sense of the text on a receipt: rows, then prices, then what each row is.
struct ReceiptParser {
    /// Decimal digits of the currency: 2 for USD, 0 for JPY.
    let exponent: Int

    func parse(_ lines: [TextLine]) -> ScannedReceipt {
        let rows = Self.rows(lines)
        // On a receipt that prints cents, a number without them is a table, an order or a phone number.
        let withCents = rows.filter { price(in: $0)?.hasDecimals == true }.count
        let needsCents = exponent > 0 && withCents >= 2

        var receipt = ScannedReceipt()
        var totals: [Money] = []
        var pendingTitle: String?
        var isPastItems = false

        for row in rows {
            let found = price(in: row).flatMap { !needsCents || $0.hasDecimals ? $0 : nil }
            let words = found?.title ?? row
            let kind = Self.kind(of: row)
            guard let found else {
                if receipt.merchant == nil, receipt.items.isEmpty, kind == nil, Self.isName(row) { receipt.merchant = row }
                // A long name can wrap: "Grilled chicken with" / "mashed potatoes 12.00".
                pendingTitle = kind == nil && Self.isName(row) ? row : nil
                continue
            }
            defer { pendingTitle = nil }
            let amount = Money(minor: abs(found.amount.minor))
            switch kind {
            case .ignored:
                continue
            case .subtotal:
                receipt.subtotal = amount
                isPastItems = true
            case .total:
                totals.append(amount)
                isPastItems = true
            case .tax:
                receipt.tax = (receipt.tax ?? .zero) + amount
            case .tip:
                receipt.tip = (receipt.tip ?? .zero) + amount
            case .discount:
                receipt.discount = (receipt.discount ?? .zero) + amount
            case nil:
                if found.amount.isNegative {
                    receipt.discount = (receipt.discount ?? .zero) + amount
                } else if !isPastItems, amount.isPositive {
                    let title = Self.itemTitle(words)
                    if Self.isName(title) {
                        receipt.items.append(.init(title: title, amount: amount))
                    } else if let pendingTitle, pendingTitle != receipt.merchant {
                        receipt.items.append(.init(title: Self.itemTitle(pendingTitle), amount: amount))
                    }
                }
            }
        }

        let worked = (receipt.subtotal ?? receipt.itemsTotal) + (receipt.tax ?? .zero) + (receipt.tip ?? .zero) - (receipt.discount ?? .zero)
        receipt.total = totals.max() ?? (worked.isPositive ? worked : nil)
        return receipt
    }

    // MARK: Rows

    /// Joins pieces that sit side by side, top to bottom. A name and its price are usually found apart.
    static func rows(_ lines: [TextLine]) -> [String] {
        let heights = lines.map(\.box.height).sorted()
        guard let typical = heights.isEmpty ? nil : heights[heights.count / 2] else { return [] }
        var rows: [[TextLine]] = []
        for line in lines.sorted(by: { $0.box.midY < $1.box.midY }) {
            // Compared with the row's last piece, so a slightly slanted row stays together.
            if let last = rows.last?.last, abs(last.box.midY - line.box.midY) < min(typical, line.box.height) * 0.55 {
                rows[rows.count - 1].append(line)
            } else {
                rows.append([line])
            }
        }
        return rows.map { row in
            row.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: " ")
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }.filter { !$0.isEmpty }
    }

    // MARK: Prices

    struct Price: Equatable {
        var amount: Money
        var hasDecimals: Bool
        /// The row without its price.
        var title: String
    }

    /// The price at the end of a row: "Pizza $1,250.50", "Tea 40/-", "Voucher -5.00", "Cola 3,50 €".
    func price(in row: String) -> Price? {
        let pattern = /(?:^|[\s:=])(?<open>\(?[-−–]?)\s?(?:[A-Z]{2,3}|Tk\.?|Rs\.?|\p{Sc})?\s?(?<minus>[-−–]?)(?<number>\d[\d.,']*)\s?(?:\p{Sc}|[A-Z]{3})?(?:\/[-=])?(?<close>[-−–)]?)\s?[A-Z*]?$/
        // Bengali and other digits count as digits.
        let plain = String(row.map { $0.isASCII ? $0 : $0.wholeNumberValue.map { Character(String($0)) } ?? $0 })
        guard let match = plain.firstMatch(of: pattern), let number = decimal(String(match.number)) else { return nil }
        let isNegative = !match.open.isEmpty || !match.minus.isEmpty || !match.close.isEmpty
        guard let money = Money(decimal: isNegative ? -number.value : number.value, exponent: exponent) else { return nil }
        return Price(amount: money, hasDecimals: number.hasDecimals, title: String(plain[..<match.range.lowerBound]))
    }

    /// The last separator is the decimal point when it's followed by as many digits as the currency has.
    private func decimal(_ text: String) -> (value: Decimal, hasDecimals: Bool)? {
        let digits = text.filter(\.isNumber)
        guard !digits.isEmpty, digits.count <= 9 else { return nil }
        if exponent > 0, let separator = text.lastIndex(where: { $0 == "." || $0 == "," }) {
            let after = text[text.index(after: separator)...]
            if after.count == exponent, after.allSatisfy(\.isNumber),
               let value = Decimal(string: "\(text[..<separator].filter(\.isNumber)).\(after)") {
                return (value, true)
            }
            // "1.5" or "12.": not a price. "1,250" is.
            guard after.count == 3 else { return nil }
        }
        return Decimal(string: digits).map { ($0, false) }
    }

    // MARK: Words

    private enum Kind { case subtotal, total, tax, tip, discount, ignored }

    private static func kind(of row: String) -> Kind? {
        let words = row.lowercased().split { !$0.isLetter }.map(String.init)
        let set = Set(words), joined = words.joined(separator: " ")
        func has(_ any: String...) -> Bool {
            any.contains { $0.contains(" ") ? " \(joined) ".contains(" \($0) ") : set.contains($0) }
        }
        if has("subtotal", "sub total", "net sales", "food total", "items total") { return .subtotal }
        if has("change", "cash", "visa", "mastercard", "amex", "card", "tendered", "tender", "paid", "bkash", "nagad", "debit",
               "credit", "auth", "approval", "table", "guests", "covers", "tel", "phone", "mobile", "date", "time", "order", "invoice",
               "bill no", "receipt no", "server", "cashier", "waiter", "bin", "points", "qty", "total items", "total qty", "rounding",
               "suggested", "saved") { return .ignored }
        if has("discount", "coupon", "promo", "voucher", "less") { return .discount }
        if has("tip", "tips", "gratuity", "service charge", "service", "svc") { return .tip }
        if has("total", "amount due", "balance due", "net payable", "payable", "to pay", "balance") {
            return has("tax", "vat") && !has("grand total", "incl", "inc") ? .tax : .total
        }
        if has("tax", "vat", "gst", "hst", "pst", "sd") { return .tax }
        return nil
    }

    /// At least two letters: not a code or a stray mark.
    private static func isName(_ text: String) -> Bool { text.filter(\.isLetter).count >= 2 }

    /// "2 x Burger @ 5.00" → "Burger".
    private static func itemTitle(_ text: String) -> String {
        var title = text
        title = title.replacing(/^\W*\d{1,3}\s*[xX×*]?\s+(?=\p{L})/, with: "")
        title = title.replacing(/\s*(?:[@xX×*]\s*)?(?:\p{Sc}\s?)?\d[\d.,]*(?:\s*[xX×*]\s*\d*)?\s*$/, with: "")
        title = title.replacing(/\s+\d{1,3}\s*[xX×]?\s*$/, with: "")
        return title.trimmingCharacters(in: CharacterSet(charactersIn: " .-–:*_@·…"))
    }
}
