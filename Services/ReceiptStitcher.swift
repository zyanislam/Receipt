import Foundation

/// One line of a receipt as it was printed, and the piece of the photo it came from.
struct ReceiptRow: Equatable, Sendable {
    var text: String
    /// How sure the text reader was, 0...1.
    var confidence = 1.0
    /// Several photos read this line, and not the same way.
    var isDisputed = false
    /// A small JPEG of just this line, to show when asking about it.
    var strip: Data?
}

/// Makes one receipt of several photos, whether they show parts of a long one or the same one again.
enum ReceiptStitcher {
    struct Joined {
        var rows: [ReceiptRow]
        /// The photos, by position, that look like receipts of their own. One group when they belong together.
        var groups: [[Int]]
    }

    static func join(_ pages: [[ReceiptRow]], parser: ReceiptParser) -> Joined {
        guard var rows = pages.first else { return Joined(rows: [], groups: []) }
        var groups = [(rows: rows, pages: [0])]
        for (index, page) in pages.enumerated().dropFirst() {
            rows = joined(rows, page, parser: parser)
            // Told apart against each group alone, so a third photo can belong to either.
            if let match = groups.firstIndex(where: { !areDifferent($0.rows, page, parser: parser) }) {
                groups[match].rows = joined(groups[match].rows, page, parser: parser)
                groups[match].pages.append(index)
            } else {
                groups.append((page, [index]))
            }
        }
        return Joined(rows: rows, groups: groups.map(\.pages))
    }

    private static func joined(_ a: [ReceiptRow], _ b: [ReceiptRow], parser: ReceiptParser) -> [ReceiptRow] {
        var pairs = matches(a, b, parser: parser, loosely: false)
        // Mostly the same lines: the same photo again, so a line that differs a little was misread in one of them.
        if pairs.count * 2 >= min(a.count, b.count) { pairs = matches(a, b, parser: parser, loosely: true) }
        let forward = merged(a, b, pairs, parser)
        guard pairs.count < 2 else { return forward }
        // Nothing in common to say which part comes first. The one that adds up, or ends with the total, does.
        let backward = merged(b, a, pairs.map { ($0.1, $0.0) }, parser)
        return parser.parse(rows: backward.map(\.text)).isBetterRead(than: parser.parse(rows: forward.map(\.text))) ? backward : forward
    }

    /// Two printed totals that disagree, and hardly a line in common.
    private static func areDifferent(_ a: [ReceiptRow], _ b: [ReceiptRow], parser: ReceiptParser) -> Bool {
        let first = parser.parse(rows: a.map(\.text)), second = parser.parse(rows: b.map(\.text))
        guard first.hasPrintedSum, second.hasPrintedSum, let one = first.total, let two = second.total, one != two,
              !first.items.isEmpty, !second.items.isEmpty else { return false }
        return matches(a, b, parser: parser, loosely: false).count * 4 < min(a.count, b.count)
    }

    /// Lines both have, in the order both have them: the longest common subsequence.
    static func matches(_ a: [ReceiptRow], _ b: [ReceiptRow], parser: ReceiptParser, loosely: Bool) -> [(Int, Int)] {
        guard !a.isEmpty, !b.isEmpty else { return [] }
        let keys = (a.map { Key($0.text, parser) }, b.map { Key($0.text, parser) })
        var best = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        var alike = Array(repeating: Array(repeating: false, count: b.count), count: a.count)
        for i in a.indices.reversed() {
            for j in b.indices.reversed() {
                alike[i][j] = keys.0[i].isAlike(keys.1[j], loosely: loosely)
                best[i][j] = alike[i][j] ? best[i + 1][j + 1] + 1 : max(best[i + 1][j], best[i][j + 1])
            }
        }
        var pairs: [(Int, Int)] = [], i = 0, j = 0
        while i < a.count, j < b.count {
            if alike[i][j], best[i][j] == best[i + 1][j + 1] + 1 {
                pairs.append((i, j))
                i += 1
                j += 1
            } else if best[i + 1][j] >= best[i][j + 1] { i += 1 } else { j += 1 }
        }
        return pairs
    }

    private static func merged(_ a: [ReceiptRow], _ b: [ReceiptRow], _ pairs: [(Int, Int)], _ parser: ReceiptParser) -> [ReceiptRow] {
        var rows: [ReceiptRow] = [], i = 0, j = 0
        for (x, y) in pairs + [(a.count, b.count)] {
            rows += a[i..<x]
            rows += b[j..<y]
            guard x < a.count else { break }
            // The one that reads like words first, then the one the reader was surer of.
            let odd = (ReceiptChecker.looksMisread(parser.name(in: a[x].text)), ReceiptChecker.looksMisread(parser.name(in: b[y].text)))
            var row = odd.0 != odd.1 ? (odd.0 ? b[y] : a[x]) : a[x].confidence >= b[y].confidence ? a[x] : b[y]
            if a[x].text == b[y].text { row.confidence = 1 } else { row.isDisputed = Key(a[x].text, parser).number != Key(b[y].text, parser).number }
            rows.append(row)
            i = x + 1
            j = y + 1
        }
        return rows
    }

    private struct Key {
        var letters: String
        /// The price as an amount, so a smudge on it makes no difference. Otherwise the last word's digits.
        var number: String

        init(_ text: String, _ parser: ReceiptParser) {
            letters = String(parser.name(in: text).lowercased().filter(\.isLetter))
            if let price = parser.amount(ofRow: text) {
                number = String(price.minor)
                return
            }
            number = text.split(separator: " ").last { $0.contains(where: \.isNumber) }.map { String($0.filter(\.isNumber)) } ?? ""
        }

        func isAlike(_ other: Key, loosely: Bool) -> Bool {
            let names = ReceiptChecker.likeness(letters, other.letters)
            if loosely { return names >= 0.6 && (number == other.number || names >= 0.85) || (!number.isEmpty && number == other.number && names >= 0.4) }
            return number == other.number && names >= 0.75
        }
    }
}
