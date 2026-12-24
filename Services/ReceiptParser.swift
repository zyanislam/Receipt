import CoreGraphics
import Foundation
import SplitKit

/// A piece of text found in a photo, and where: 0...1 from the top left.
struct TextLine: Equatable, Sendable {
    var text: String
    var box: CGRect
    /// Where it is on the picture itself, before straightening. 0...1 from the top left.
    var spot = CGRect.zero
    var confidence = 1.0
}

/// What a receipt says, as far as it could be read.
struct ScannedReceipt: Equatable, Sendable {
    struct Item: Equatable, Sendable {
        var title: String
        /// For the whole line: "2 Burger 10.00" is 10.
        var amount: Money
        /// The line it was printed on.
        var row: Int?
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

    /// The items are exactly what the receipt says. Needs something printed to compare with.
    var addsUp: Bool { !items.isEmpty && hasPrintedSum && missing.isZero }
    /// A subtotal or total was read, not worked out.
    var hasPrintedSum = false

    func isBetterRead(than other: ScannedReceipt) -> Bool {
        if addsUp != other.addsUp { return addsUp }
        if hasPrintedSum != other.hasPrintedSum { return hasPrintedSum }
        let mine = abs(missing.minor), theirs = abs(other.missing.minor)
        return hasPrintedSum && mine != theirs ? mine < theirs : items.count > other.items.count
    }

    /// How far the items are from what the receipt says they should add up to: positive when some are missing.
    var missing: Money {
        // Prices often have the tax in them; then it's printed under the total just to say so.
        if itemsTotal == total { return .zero }
        let printed = subtotal ?? total.map { $0 - (tax ?? .zero) - (tip ?? .zero) + (discount ?? .zero) }
        return printed.map { $0 - itemsTotal } ?? .zero
    }
}

/// Makes sense of the text on a receipt: rows, then prices, then what each row is.
struct ReceiptParser {
    /// Decimal digits of the currency: 2 for USD, 0 for JPY.
    let exponent: Int

    func parse(_ lines: [TextLine]) -> ScannedReceipt { parse(rows: Self.rows(lines)) }

    func parse(rows: [String]) -> ScannedReceipt {
        // On a receipt that prints cents, a number without them is a table, an order or a phone number.
        let withCents = rows.filter { price(in: $0)?.hasDecimals == true }.count
        let needsCents = exponent > 0 && withCents >= 2

        var receipt = ScannedReceipt()
        var totals: [Money] = []
        var found: [Found] = []
        /// Lines that may be items, but aren't sure enough to add without a reason.
        var doubtful: [Found] = []
        var pendingTitle: String?
        var isPastItems = false

        for (index, row) in rows.enumerated() {
            let kind = Self.kind(of: row)
            let any = price(in: row)
            guard let price = any.flatMap({ !needsCents || $0.hasDecimals ? $0 : nil }) else {
                if receipt.merchant == nil, found.isEmpty, kind == nil, Self.isName(row) { receipt.merchant = row }
                // A long name can wrap: "Grilled chicken with" / "mashed potatoes 12.00".
                pendingTitle = kind == nil && Self.isName(row) ? row : nil
                if let any, !isPastItems, any.amount.isPositive {
                    doubtful.append(Found(row: index, title: Self.itemTitle(any.title), amount: any.amount))
                }
                continue
            }
            defer { pendingTitle = nil }
            let amount = Money(minor: abs(price.amount.minor))
            let title = Self.itemTitle(price.title)
            switch kind {
            case .ignored:
                if !isPastItems, price.amount.isPositive { doubtful.append(Found(row: index, title: title, amount: amount)) }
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
                if price.amount.isNegative {
                    receipt.discount = (receipt.discount ?? .zero) + amount
                } else if !isPastItems, amount.isPositive {
                    if Self.isName(title) {
                        found.append(Found(row: index, title: title, amount: amount))
                    } else if let pendingTitle, pendingTitle != receipt.merchant {
                        found.append(Found(row: index, title: Self.withoutCount(pendingTitle), amount: amount))
                    } else if let last = found.last, last.row == index - 1, Self.isCountTimesPrice(price.title) {
                        // "Coca Cola 250" / "2 x 45  90": the 250 was part of the name.
                        found[found.count - 1] = Found(row: index, title: Self.withoutCount(rows[index - 1]), amount: amount)
                    } else {
                        doubtful.append(Found(row: index, title: "", amount: amount))
                    }
                }
            }
        }

        receipt.items = found.map(\.item)
        receipt.hasPrintedSum = receipt.subtotal != nil || !totals.isEmpty
        receipt.total = totals.max()
        if receipt.hasPrintedSum, let certain = Self.adding(up: receipt.missing, from: doubtful) {
            receipt.items = (found + certain).sorted { $0.row < $1.row }.map(\.item)
        }
        if receipt.total == nil {
            let worked = (receipt.subtotal ?? receipt.itemsTotal) + (receipt.tax ?? .zero) + (receipt.tip ?? .zero) - (receipt.discount ?? .zero)
            receipt.total = worked.isPositive ? worked : nil
        }
        return receipt
    }

    private struct Found {
        var row: Int
        var title: String
        var amount: Money

        var item: ScannedReceipt.Item {
            .init(title: ReceiptParser.isName(title) ? title : String(localized: "Item"), amount: amount, row: row)
        }
    }

    /// The doubtful lines that are exactly what's missing: one, two, or all of them. Trying every combination
    /// would sooner or later match by chance.
    private static func adding(up missing: Money, from doubtful: [Found]) -> [Found]? {
        guard missing.isPositive else { return nil }
        if let one = doubtful.first(where: { $0.amount == missing }) { return [one] }
        for (index, first) in doubtful.enumerated() {
            if let second = doubtful[(index + 1)...].first(where: { $0.amount + first.amount == missing }) { return [first, second] }
        }
        return doubtful.map(\.amount).sum() == missing ? doubtful : nil
    }

    // MARK: Rows

    /// Joins pieces that sit side by side, top to bottom. A name and its price are usually found apart.
    static func rows(_ lines: [TextLine]) -> [String] {
        grouped(lines).map { text(of: $0) }
    }

    private static func text(of row: [TextLine]) -> String {
        row.map(\.text).joined(separator: " ").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The same, with how sure the reader was and a picture of each line.
    static func receiptRows(_ lines: [TextLine], strip: (CGRect) -> Data? = { _ in nil }) -> [ReceiptRow] {
        grouped(lines).map { row in
            let place = row.dropFirst().reduce(row[0].spot) { $0.union($1.spot) }
            return ReceiptRow(text: text(of: row), confidence: row.map(\.confidence).min() ?? 1, strip: strip(place))
        }
    }

    private static func grouped(_ lines: [TextLine]) -> [[TextLine]] {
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
        return rows.map { row in row.sorted { $0.box.minX < $1.box.minX } }.filter { !text(of: $0).isEmpty }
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
        let pattern = /(?:^|[\s:=])(?<open>\(?[-−–]?)\s?(?:[A-Z]{2,3}|Tk\.?|Rs\.?|\p{Sc})?\s?(?<minus>[-−–]?)(?<number>\d[\d.,']*)\s?(?:\p{Sc}|(?<code>[A-Z]{3}))?(?:\/[-=])?(?<close>[-−–)]?)\s?(?<mark>[A-Z*][A-Z0-9]?)?$/
        // Bengali and other digits count as digits.
        let plain = Self.repaired(String(row.map { $0.isASCII ? $0 : $0.wholeNumberValue.map { Character(String($0)) } ?? $0 }))
        guard let match = plain.firstMatch(of: pattern), let number = decimal(String(match.number)) else { return nil }
        // "900.00 T1" has a tax mark; "250 ML" is a size.
        if !number.hasDecimals, (match.mark?.count ?? 0) > 1 || match.code.map({ !Self.currencies.contains(String($0)) }) == true { return nil }
        let isNegative = !match.open.isEmpty || !match.minus.isEmpty || !match.close.isEmpty
        guard let money = Money(decimal: isNegative ? -number.value : number.value, exponent: exponent) else { return nil }
        return Price(amount: money, hasDecimals: number.hasDecimals, title: String(plain[..<match.range.lowerBound]))
    }

    /// One amount written by itself.
    func amount(_ text: String) -> Money? { price(in: text.trimmingCharacters(in: .whitespaces))?.amount }

    /// The price at the end of a row.
    func amount(ofRow row: String) -> Money? { price(in: row)?.amount }

    /// A row's words, without its count and prices.
    func name(in row: String) -> String { Self.itemTitle(price(in: row)?.title ?? row) }

    /// Every amount in a row, wherever it stands.
    func amounts(in row: String) -> [Money] {
        let words = row.split(separator: " ").map(String.init)
        return words.compactMap { amount($0) } + [price(in: row)?.amount].compactMap { $0 }
    }

    private static let currencies = Set(Locale.commonISOCurrencyCodes)

    /// Codes that are also words on receipts: "2 CUP 4.00", "TOP 10.00", "ALL 3.00".
    private static let wordCodes: Set<String> = ["ALL", "ANG", "BAM", "COP", "CUP", "GEL", "LAK", "MAD", "MOP", "PEN", "SOS", "TOP", "TRY", "WON"]
    /// Only signs one currency has. "$" and "¥" could be several.
    private static let signs: [Character: String] = ["€": "EUR", "£": "GBP", "₹": "INR", "৳": "BDT", "₺": "TRY", "₩": "KRW", "₫": "VND", "฿": "THB", "₱": "PHP", "₴": "UAH", "₦": "NGN", "₪": "ILS"]

    /// The currency printed next to the prices, when it says. The one with the total wins, then the most frequent:
    /// tourist places also print what it would be in euros.
    static func currency(in rows: [String]) -> String? {
        var counts: [String: Int] = [:], withTotal: [String: Int] = [:]
        for row in rows {
            var found: Set<String> = []
            for match in row.matches(of: /(?:^|[^\p{L}])([A-Z]{3})\s?\d+[.,]?\d|\d\s?([A-Z]{3})(?![\p{L}\d])/) {
                let code = String(match.1 ?? match.2 ?? "")
                if currencies.contains(code), !wordCodes.contains(code) { found.insert(code) }
            }
            for match in row.matches(of: /(\p{Sc})\s?\d|\d\s?(\p{Sc})(?![\p{L}])/) {
                if let sign = (match.1 ?? match.2)?.first, let code = signs[sign] { found.insert(code) }
            }
            let kind = kind(of: row)
            // "Entspricht in Euro 36.33 EUR" isn't what was paid.
            if found.count != 1 || (kind == .ignored && row.lowercased().contains("entspricht")) { continue }
            counts[found.first!, default: 0] += 1
            if kind == .total { withTotal[found.first!, default: 0] += 1 }
        }
        func most(_ counts: [String: Int]) -> String? {
            // Two that are equally likely: better not to say.
            let sorted = counts.sorted { $0.value > $1.value }
            return sorted.count > 1 && sorted[0].value == sorted[1].value ? nil : sorted.first?.key
        }
        return most(withTotal) ?? most(counts)
    }

    /// Undoes what small or faint print does to the price at the end: "9OO. 0O." is "900.00".
    private static func repaired(_ row: String) -> String {
        var row = row.replacing(/(?:\.{2,}|…|·{2,}|_{2,})/, with: " ")
        row = row.replacing(/[\s.,:;|]+$/, with: "")
        // A speck or an edge stuck to a price: "393.00ł", or on its last digit: "638.0îŚ". Capital letters can be tax marks, so they stay.
        row = row.replacing(/([.,]\d{1,2})[^\s\d.,%\/A-Z\p{Sc})\-−–]{1,3}$/) { "\($0.1)" }
        row = row.replacing(/(\d)\s?([.,])\s?([\dOo]{2})(?=\D{0,4}$)/) { "\($0.1)\($0.2)\($0.3)" }
        return row.replacing(/(?:^|\s)[\dOo]*\d[\dOo]*[.,][\dOo]{2}(?=\D{0,4}$)/) { String($0.output).replacing(/[Oo]/, with: "0") }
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
            // "900.0" lost its last digit.
            if exponent == 2, after.count == 1, digits.count >= 3, let value = Decimal(string: "\(text[..<separator].filter(\.isNumber)).\(after)") {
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
        if has("subtotal", "sub total", "net sales", "food total", "items total", "zwischensumme", "sous total", "subtotale") { return .subtotal }
        if has("change", "cash", "visa", "mastercard", "amex", "card", "tendered", "tender", "paid", "bkash", "nagad", "debit",
               "credit", "auth", "approval", "table", "guests", "covers", "tel", "phone", "mobile", "date", "time", "order", "invoice",
               "bill no", "receipt no", "server", "cashier", "waiter", "bin", "points", "qty", "total items", "total qty", "rounding",
               "suggested", "saved", "tisch", "rechnung", "rech", "datum", "fecha", "mesa", "tavolo", "entspricht", "gegeben", "rückgeld", "bar gegeben") { return .ignored }
        if has("discount", "coupon", "promo", "voucher", "less") { return .discount }
        if has("tip", "tips", "gratuity", "service charge", "service", "svc", "trinkgeld", "servizio", "servicio", "propina") { return .tip }
        if has("total", "amount due", "balance due", "net payable", "payable", "to pay", "balance", "summe", "gesamt", "gesamtbetrag", "totale", "montant", "importe") {
            return has("tax", "vat", "mwst", "tva", "iva") && !has("grand total", "incl", "inc", "inkl") ? .tax : .total
        }
        if has("tax", "vat", "gst", "hst", "pst", "sd", "mwst", "tva", "iva", "ust") { return .tax }
        return nil
    }

    /// At least two letters: not a code or a stray mark.
    static func isName(_ text: String) -> Bool { text.filter(\.isLetter).count >= 2 }

    /// The second x and X in these patterns are the Cyrillic letters, which Vision sometimes sees instead.
    /// "2 x Burger @ 5.00" → "Burger", "1. 10023 Kacchi 2 PCS x 450.00 5%" → "Kacchi".
    /// Empty when there's only a count and a price.
    private static func itemTitle(_ text: String) -> String {
        var text = withoutCount(text)
        // A name ends where the first price starts: "Schnitzel à 22.00 C" is a schnitzel.
        if let match = text.firstMatch(of: /^(?<name>.*?\p{L}{2,}.*?)\s+(?:[@àáâa]\s+)?(?:\p{Sc}|[A-Z]{3})?\s?\d+[.,]\d{2}(?!\d).*$/),
           match.name.split(separator: " ").contains(where: { $0.filter(\.isLetter).count > 1 && !units.contains($0.lowercased()) }) { text = String(match.name) }
        var words = text.split(separator: " ").map(String.init)
        var hasRemoved = false
        while let last = words.last {
            let isUnit = hasRemoved && units.contains(last.lowercased().filter(\.isLetter))
            guard isUnit || last.wholeMatch(of: /[(@xXхХ×*\p{Sc}]?\d[\d.,]*%?[)xXхХ×*\p{Sc}]?|[@xXхХ×*àáâa]|\d+[.,]\d*\p{L}{1,3}|\p{Sc}|\W+/) != nil || currencies.contains(last) else { break }
            words.removeLast()
            hasRemoved = true
        }
        return words.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " .-–:*_@·…"))
    }

    /// Without a line number, an item code or how many at the start: "2xLatte", "1. Latte", "10023 Latte".
    private static func withoutCount(_ text: String) -> String {
        text.replacing(/^[^\p{L}\p{N}]+/, with: "")
            .replacing(/^\d{1,3}[.)]\s*(?=[\p{L}\d])/, with: "")
            .replacing(/^\d{4,}\s+(?=.*\p{L})/, with: "")
            .replacing(/^\d{1,3}(?:\s*[xXхХ×*]\s*|\s+)(?=\p{L})/, with: "")
            // "1xLatte" with the 1 misread.
            .replacing(/^[Iil|]x(?=\p{Lu})/, with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: " .-–:*_@·…"))
    }

    private static let units: Set<String> = ["pc", "pcs", "pce", "nos", "no", "ea", "each", "unit", "units", "plate", "kg", "g", "stk"]

    /// "2 x 450.00", "1.000 PCS @ 450".
    private static func isCountTimesPrice(_ text: String) -> Bool {
        text.firstMatch(of: /^\W*\d[\d.]*\s*\p{L}{0,5}\s*[xXхХ×*@]\s*\p{Sc}?\d/) != nil
    }
}
