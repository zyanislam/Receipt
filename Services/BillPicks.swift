import CryptoKit
import Foundation
import SplitKit

/// A bill friends are picking their items from, as the service keeps it for the app: ids only.
struct BillAsk: Codable, Equatable, Identifiable, Sendable {
    /// What one friend ticked. Empty means they had only what the whole table shared.
    struct Answer: Codable, Equatable, Sendable {
        var person: UUID
        var lines: [String]
        /// Milliseconds since 1970.
        var at: Double
    }

    /// The expense's own id, so a bill has one link however often it's sent.
    var id: UUID
    /// Who was asked. Not you: you pick in the app.
    var people: [UUID]
    /// The items on their page. See `BillPicks.ids`.
    var lines: [String]
    var answers: [Answer]

    /// Who hasn't answered yet, in the order they were asked.
    var waiting: [UUID] { people.filter { person in !answers.contains { $0.person == person } } }
    var answered: Int { people.count - waiting.count }
    var isComplete: Bool { waiting.isEmpty }
    var lastAnswer: Double { answers.map(\.at).max() ?? 0 }
}

/// Puts what friends ticked together with what the bill says. Only suggests: nothing is saved here.
enum BillPicks {
    /// A name for each item, made from what's printed. Saving a bill makes new `ExpenseItem`s, but as long as an item reads
    /// the same, it's the same one on the friends' page.
    static func ids(of items: [ItemDraft]) -> [String] {
        var seen: [String: Int] = [:]
        return items.map { item in
            let printed = "\(item.title)\n\(item.amount.minor)"
            let copy = seen[printed, default: 0]
            seen[printed] = copy + 1
            return SHA256.hash(data: Data("\(printed)\n\(copy)".utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
        }
    }

    /// Who had one item: your word first, then the person's own answer, then what the bill already said.
    /// So an answer only ever changes that person's own part. In the order of `members`; empty means everyone shares it.
    static func who(had id: String, saved: [UUID], ask: BillAsk, said: [UUID: Bool], members: [UUID]) -> [UUID] {
        // Nobody was asked about it: it was added or changed after the link was sent.
        let answers = ask.lines.contains(id) ? ask.answers : []
        return members.filter { person in
            said[person] ?? answers.first { $0.person == person }.map { $0.lines.contains(id) } ?? saved.contains(person)
        }
    }
}
