import Foundation
import Observation
import SplitKit

/// Who gets this bill: luck, or whoever is furthest behind. Nothing is saved: it only fills in who paid on a new bill.
@MainActor
@Observable
final class WhoPaysModel {
    enum Way: CaseIterable { case luck, turn }

    let people: [Person]
    private let formatter: MoneyFormatter
    /// Where everyone stood when the page was opened.
    private let net: [UUID: Money]

    var way = Way.luck { didSet { if way != oldValue { clear() } } }
    private(set) var sittingOut: Set<UUID> = []
    private(set) var isPicking = false
    /// Where the ring is now.
    private(set) var ringAt: UUID?
    private(set) var picked: Person?

    init(hangout: Hangout, service: HangoutService) {
        people = hangout.orderedPeople
        formatter = hangout.formatter
        let result = try? service.calculate(hangout).get()
        net = Dictionary(uniqueKeysWithValues: people.map { ($0.id, result?.net[MemberID($0.id)] ?? .zero) })
    }

    var playing: [Person] { people.filter { !sittingOut.contains($0.id) } }

    /// Whoever owes the most. Several when they owe the same, nobody when nobody owes anything.
    var furthestBehind: [Person] {
        let least = playing.compactMap { net[$0.id] }.min() ?? .zero
        return least.isNegative ? playing.filter { net[$0.id] == least } : []
    }

    private var candidates: [Person] {
        guard way == .turn, !furthestBehind.isEmpty else { return playing }
        return furthestBehind
    }

    /// Picking again could give someone else.
    var canPickAgain: Bool { candidates.count > 1 }

    /// A choice needs at least two people.
    func canToggle(_ person: Person) -> Bool {
        !isPicking && (sittingOut.contains(person.id) || playing.count > 2)
    }

    func toggle(_ person: Person) {
        guard canToggle(person) else { return }
        if sittingOut.remove(person.id) == nil { sittingOut.insert(person.id) }
        clear()
    }

    private func clear() {
        picked = nil
        ringAt = nil
    }

    // MARK: Picking

    struct Choice {
        var winner: Person
        /// Where the ring stops, round the table, ending at the winner. Only the winner when there was nothing to draw.
        var stops: [UUID]
    }

    func choose(using generator: inout some RandomNumberGenerator) -> Choice? {
        let candidates = candidates
        guard let winner = candidates.randomElement(using: &generator) else { return nil }
        guard candidates.count > 1, let end = candidates.firstIndex(where: { $0.id == winner.id }) else {
            return Choice(winner: winner, stops: [winner.id])
        }
        // Whole rounds, then on to the winner. It says nothing about who it'll be: where it starts depends on them.
        let count = max(Self.fewestStops, candidates.count * 2)
        return Choice(winner: winner, stops: (0..<count).reversed().map { back in
            candidates[((end - back) % candidates.count + candidates.count) % candidates.count].id
        })
    }

    private static let fewestStops = 14

    /// Sends the ring round the table, slower and slower.
    /// - Parameter pace: how long the first stop lasts. Zero goes straight to the winner.
    func pick(pace: Duration = .milliseconds(55)) async {
        var generator = SystemRandomNumberGenerator()
        guard !isPicking, let choice = choose(using: &generator) else { return }
        isPicking = true
        defer { isPicking = false }
        clear()
        if pace > .zero {
            for (index, stop) in choice.stops.enumerated().dropLast() {
                ringAt = stop
                let done = Double(index) / Double(choice.stops.count)
                do { try await Task.sleep(for: pace * (1 + 6 * done * done * done)) } catch { return clear() }
            }
        }
        ringAt = choice.winner.id
        picked = choice.winner
    }

    // MARK: Words

    /// How this way of picking works, or why it was them.
    var note: String {
        switch way {
        case .luck: return String(localized: "Everyone has the same chance.")
        case .turn:
            if let picked, let owes = net[picked.id], owes.isNegative {
                if furthestBehind.count > 1 {
                    let names = furthestBehind.map(\.displayName).formatted(.list(type: .and))
                    return String(localized: "\(names) owe the most, \(formatter.string(-owes)) each, so luck decided.")
                }
                return picked.isMe ? String(localized: "You owe the most: \(formatter.string(-owes)).")
                                   : String(localized: "\(picked.displayName) owes the most: \(formatter.string(-owes)).")
            }
            return furthestBehind.isEmpty ? String(localized: "Nobody owes anything yet, so luck decides.")
                                          : String(localized: "Whoever owes the most gets this one.")
        }
    }

    /// "Leo pays this one".
    var spoken: String? {
        picked.map { $0.isMe ? String(localized: "You pay this one") : String(localized: "\($0.displayName) pays this one") }
    }
}
