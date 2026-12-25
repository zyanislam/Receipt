import Foundation
import SplitKit
import SwiftData

/// News about a bill, for one pop-up that's replaced as more friends answer.
struct PickNews: Equatable {
    var billID: UUID
    var title: String
    var body: String
}

/// Friends say what they had: one link for the whole group. What they tick is kept as answers, and changes nothing until
/// you've looked at it (`PicksModel`).
extension MailService {
    typealias Pick = (ask: BillAsk, expense: Expense, hangout: Hangout)

    /// Bills friends are picking from. All of them, or one hangout's.
    func picks(in hangout: Hangout? = nil) -> [Pick] {
        asks.compactMap { ask in
            guard let expense = try? expense(ask.id), let home = expense.hangout, hangout == nil || home.id == hangout?.id else { return nil }
            return (ask, expense, home)
        }
    }

    func ask(about expense: Expense) -> BillAsk? { asks.first { $0.id == expense.id } }

    /// Only a bill whose items decide the shares, with someone else on it.
    func canAsk(about expense: Expense) -> Bool {
        isConnected && expense.itemsDecide && !(expense.items ?? []).isEmpty && sharing(expense).contains { !$0.isMe }
    }

    /// Puts the bill's items on a page for everyone who shares it. Sending it again brings the same page up to date.
    func pickLink(for expense: Expense) async throws -> FriendLink {
        guard let hangout = expense.hangout, canAsk(about: expense), let me = try me() else { throw MailError.server }
        guard me.name != PeopleService.defaultMyName else { throw MailError.yourName }
        let people = sharing(expense), items = expense.itemDrafts
        let formatter = expense.bill.map { MoneyFormatter(currencyCode: $0.currencyCode) } ?? hangout.formatter
        let known = Set(people.map(\.id))
        let bill = NewBill(
            title: String(expense.title.prefix(200)), ownerName: String(me.name.prefix(100)),
            people: people.map { .init(id: $0.id, name: String($0.name.prefix(100)), isOwner: $0.isMe) },
            lines: zip(BillPicks.ids(of: items), items).map { id, item in
                .init(id: id, title: String(item.title.prefix(200)), priceText: formatter.string(item.amount),
                      pickedBy: item.memberIDs.filter(known.contains))
            }
        )
        // Before it's online, or a refresh in between would take it for one that's done.
        let wasFinished = finished.remove(expense.id) != nil
        let data: Data
        do {
            data = try await call("PUT", "/\(expense.id.uuidString)", of: "bills", body: JSONEncoder().encode(bill), forLink: true)
        } catch {
            if wasFinished { finished.insert(expense.id) }
            throw error
        }
        guard let link = try? JSONDecoder().decode(Page.self, from: data).link else { throw MailError.server }
        await refresh()
        return FriendLink(url: link, message: String(localized: "What did you have at \(expense.title)? Tap your name and tick it here:"))
    }

    /// The answers were used, or aren't wanted any more. Forgotten here now, and online as soon as the service can be reached.
    func finish(_ billID: UUID) {
        finished.insert(billID)
        setSaid(nil, about: billID)
        keep(asks: asks.filter { $0.id != billID })
    }

    // MARK: Your own word

    /// What you ticked or fixed yourself, by item and person. Kept on this iPhone until the answers are used.
    func said(about billID: UUID) -> [String: [UUID: Bool]] {
        (defaults.dictionary(forKey: Keys.said)?[billID.uuidString] as? Data)
            .flatMap { try? JSONDecoder().decode([String: [UUID: Bool]].self, from: $0) } ?? [:]
    }

    func setSaid(_ said: [String: [UUID: Bool]]?, about billID: UUID) {
        var all = defaults.dictionary(forKey: Keys.said) ?? [:]
        all[billID.uuidString] = said.flatMap { try? JSONEncoder().encode($0) }
        defaults.set(all, forKey: Keys.said)
    }

    // MARK: News

    /// Answers you haven't looked at.
    func isNew(_ ask: BillAsk) -> Bool { ask.lastAnswer > (looked[ask.id.uuidString] ?? 0) }

    func markLooked(_ billID: UUID) {
        guard let ask = asks.first(where: { $0.id == billID }), isNew(ask) else { return }
        looked[billID.uuidString] = ask.lastAnswer
    }

    /// Takes in what the service has. Returns bills to close there: used, deleted, or without items by now.
    func update(bills: [BillAsk]) throws -> [UUID] {
        let before = Dictionary(uniqueKeysWithValues: asks.map { ($0.id, $0) })
        var active: [BillAsk] = [], done: [UUID] = [], news: [(news: PickNews, hangout: Hangout)] = []
        for ask in bills {
            guard !finished.contains(ask.id), let expense = try expense(ask.id), let hangout = expense.hangout, canAsk(about: expense) else {
                done.append(ask.id)
                continue
            }
            active.append(ask)
            let old = before[ask.id]?.answers ?? []
            let fresh = ask.answers.filter { answer in !old.contains { $0.person == answer.person && $0.at >= answer.at } }
            if !fresh.isEmpty && lookingAt != ask.id { news.append((Self.news(ask, fresh.map(\.person), expense, hangout), hangout)) }
        }
        // Closed there by now, so there's nothing left to remember.
        let listed = Set(bills.map(\.id))
        finished.formIntersection(listed)
        for id in before.keys where !active.contains(where: { $0.id == id }) { setSaid(nil, about: id) }
        looked = looked.filter { id, _ in active.contains { $0.id.uuidString == id } }
        keep(asks: active)
        if let lookingAt { markLooked(lookingAt) }
        if !news.isEmpty { onPicks(news) }
        return done
    }

    private static func news(_ ask: BillAsk, _ people: [UUID], _ expense: Expense, _ hangout: Hangout) -> PickNews {
        let names = people.compactMap { hangout.person($0)?.name }
        let title = if ask.isComplete && ask.people.count > 1 {
            String(localized: "Everyone has picked")
        } else if names.count == 1 {
            String(localized: "\(names[0]) picked what they had")
        } else {
            String(localized: "\(names.count) friends picked what they had")
        }
        return PickNews(billID: ask.id, title: title, body: ask.isComplete
            ? String(localized: "\(expense.title) · Tap to check it")
            : String(localized: "\(expense.title) · \(ask.answered) of \(ask.people.count) so far"))
    }

    // MARK: Helpers

    private func sharing(_ expense: Expense) -> [Person] {
        (expense.hangout?.orderedPeople ?? []).filter { expense.participantIDs.isEmpty || expense.participantIDs.contains($0.id) }
    }

    private struct NewBill: Encodable {
        struct Guest: Encodable {
            var id: UUID
            var name: String
            var isOwner: Bool
        }

        struct Line: Encodable {
            var id: String
            var title: String
            var priceText: String
            var pickedBy: [UUID]
        }

        var title: String
        var ownerName: String
        var people: [Guest]
        var lines: [Line]
    }
}
