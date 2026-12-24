import Foundation
import SplitKit

/// Something the app would rather ask than guess.
enum ReceiptDoubt: Equatable, Sendable {
    /// The name didn't read well. Maybe there's a guess.
    case name(suggestion: String?)
    case price
}

/// Decides what to believe. The on-device model is good with words but makes things up, so nothing it says is
/// used unless the receipt itself agrees: names must look like what was read, amounts must be printed, and the
/// items must add up.
enum ReceiptChecker {
    // MARK: Names

    /// 1 for the same text, 0 for nothing in common.
    static func likeness(_ a: String, _ b: String) -> Double {
        let longest = max(a.lowercased().count, b.lowercased().count)
        return longest == 0 ? 1 : 1 - Double(edits(a, b)) / Double(longest)
    }

    /// How many letters differ, whatever their case.
    static func edits(_ a: String, _ b: String) -> Int {
        let a = Array(a.lowercased()), b = Array(b.lowercased())
        guard !a.isEmpty, !b.isEmpty else { return max(a.count, b.count) }
        var row = Array(0...b.count)
        for i in 1..<(a.count + 1) {
            var diagonal = row[0]
            row[0] = i
            for j in 1..<(b.count + 1) {
                let cost = a[i - 1] == b[j - 1] ? diagonal : min(diagonal, row[j], row[j - 1]) + 1
                diagonal = row[j]
                row[j] = cost
            }
        }
        return row[b.count]
    }

    /// Not how a name is written: "Glok1", "Ch8ospàt211", "฿ickt", "IxSchnitzel". Sizes like "250ml" are fine.
    static func looksMisread(_ name: String) -> Bool {
        name.filter(\.isLetter).count < 2
            || name.lowercased().hasPrefix("ß")
            || name.firstMatch(of: /\p{L}\d/) != nil
            || name.firstMatch(of: /[^\p{L}\p{M}\p{N}\s&'’`´"“”().,\/%+\-–:#*!°]/) != nil
            // A capital inside a word, except as in McFlurry.
            || name.replacing(/\bMa?c(?=\p{Lu})/, with: "").firstMatch(of: /\p{Ll}\p{Lu}/) != nil
    }

    /// The name to show, and whether to ask about it.
    /// - Parameter guess: the model's spelling. Nil without a model.
    static func name(_ read: String, guess: (text: String, isSure: Bool)?) -> (name: String, doubt: ReceiptDoubt?) {
        // "Item" stands for a price without a readable name.
        let isOdd = looksMisread(read) || read == String(localized: "Item")
        guard let guess, !guess.text.isEmpty else { return (read, isOdd ? .name(suggestion: nil) : nil) }
        // "liramisu" looks like a word, but not one the model knows. A right name it doesn't know is asked about too:
        // better one question too many than claiming to be sure.
        if guess.text == read { return (read, isOdd || !guess.isSure ? .name(suggestion: nil) : nil) }
        let edits = edits(read, guess.text), close = likeness(read, guess.text), isFine = !looksMisread(guess.text)
        if isOdd {
            // A bad line: a near guess is almost surely right, a far one is worth asking about.
            if guess.isSure && isFine && edits <= 2 && close >= 0.7 { return (guess.text, nil) }
            return (read, .name(suggestion: guess.isSure && isFine ? guess.text : nil))
        }
        guard guess.isSure else { return (read, .name(suggestion: nil)) }
        // The model likes capitals and drops accents. The receipt knows better.
        if read.compare(guess.text, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame { return (read, nil) }
        // One wrong letter is corrected. With more it's another word: "Gred salmor" became "Red salmon", but it was grilled.
        if isFine && edits == 1 && close >= 0.8 { return (guess.text, nil) }
        // It only left something out, such as "250ml".
        if read.localizedCaseInsensitiveContains(guess.text) { return (read, nil) }
        return (read, .name(suggestion: isFine && close >= 0.5 ? guess.text : nil))
    }

    // MARK: Items

    /// What the model made of the text, if the receipt agrees with every bit of it. Nil otherwise.
    /// - Parameter parsed: what the parser made of the same rows, for the printed sums.
    static func verified(_ reading: ReceiptHelper.Reading, rows: [ReceiptRow], parsed: ScannedReceipt, parser: ReceiptParser) -> ScannedReceipt? {
        let printed = rows.map { parser.amounts(in: $0.text) }
        var used: Set<Int> = []
        var items: [ScannedReceipt.Item] = []
        for item in reading.items {
            guard let amount = parser.amount(item.amount), amount.isPositive else { return nil }
            // The row it's printed on, once: the same price twice needs two rows.
            let candidates = rows.indices.filter { !used.contains($0) && printed[$0].contains(amount) }
            guard let row = candidates.max(by: { likeness(rows[$0].text, item.name) < likeness(rows[$1].text, item.name) }) else { return nil }
            used.insert(row)
            items.append(.init(title: item.name, amount: amount, row: row))
        }
        var result = parsed
        result.items = items
        if result.total == nil || !result.hasPrintedSum, let total = parser.amount(reading.total), printed.joined().contains(total) {
            result.total = total
            result.hasPrintedSum = true
        }
        return result.addsUp ? result : nil
    }
}
