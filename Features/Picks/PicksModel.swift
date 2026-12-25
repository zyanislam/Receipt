import Foundation
import Observation
import SplitKit

/// Going through what friends ticked on one bill, with the shares it would make. The bill changes only with `use()`.
@MainActor
@Observable
final class PicksModel: Identifiable {
    struct Row: Identifiable, Equatable {
        /// Its name on the friends' page.
        var id: String
        var title: String
        var amount: Money
        /// Empty = everyone.
        var members: Set<UUID>
        var isOnPage: Bool
    }

    let expense: Expense
    let hangout: Hangout
    private(set) var ask: BillAsk
    private(set) var rows: [Row] = []

    /// The bill with the picks filled in, so it's split and checked the way it always is.
    @ObservationIgnored private let editor: ExpenseEditorModel
    @ObservationIgnored private let saved: [ItemDraft]
    @ObservationIgnored private let ids: [String]
    @ObservationIgnored private let mail: MailService
    /// What you said yourself, by item and person.
    @ObservationIgnored private var said: [String: [UUID: Bool]]

    init(_ pick: MailService.Pick, hangouts: HangoutService, mail: MailService) {
        expense = pick.expense
        hangout = pick.hangout
        ask = pick.ask
        self.mail = mail
        saved = pick.expense.itemDrafts
        ids = BillPicks.ids(of: saved)
        said = mail.said(about: pick.ask.id)
        editor = ExpenseEditorModel(hangout: pick.hangout, expense: pick.expense, service: hangouts)
        fill()
    }

    var billFormatter: MoneyFormatter { editor.billFormatter }
    var formatter: MoneyFormatter { editor.formatter }

    // MARK: People

    /// Everyone who shares this bill.
    var members: [Person] { editor.members.filter { editor.participantIDs.contains($0.id) } }
    var me: Person? { members.first(where: \.isMe) }

    /// Nil for you, and for someone who wasn't asked.
    func hasAnswered(_ person: Person) -> Bool? {
        ask.people.contains(person.id) ? !ask.waiting.contains(person.id) : nil
    }

    func share(of person: Person) -> Money { editor.share(for: person.id) }

    /// Whose part may still be missing: friends who haven't answered, and you when you haven't ticked a thing.
    var missing: [Person] {
        members.filter { person in
            if person.isMe { return !rows.contains { $0.members.contains(person.id) } }
            return hasAnswered(person) == false
        }
    }

    // MARK: Items

    /// "Ana, Rafi". Nil when nobody had it for themselves.
    func who(had row: Row) -> String? {
        let names = members.filter { row.members.contains($0.id) }.map(\.displayName)
        return names.isEmpty ? nil : names.joined(separator: ", ")
    }

    func isMine(_ row: Row) -> Bool { me.map { row.members.contains($0.id) } ?? false }

    func toggleMine(_ row: Row) {
        guard let me else { return }
        said[row.id, default: [:]][me.id] = !isMine(row)
        keepSaid()
    }

    /// Your word counts from here on, but only about the people you changed.
    func setMembers(_ new: Set<UUID>, of id: String) {
        guard let row = rows.first(where: { $0.id == id }), row.members != new else { return }
        for person in members where row.members.contains(person.id) != new.contains(person.id) {
            said[id, default: [:]][person.id] = new.contains(person.id)
        }
        keepSaid()
    }

    // MARK: Answers

    /// Friends may still be answering while you look.
    func update() {
        guard let new = mail.asks.first(where: { $0.id == ask.id }), new != ask else { return }
        ask = new
        fill()
    }

    /// Why the shares can't be worked out like this, if they can't.
    var problem: String? { editor.problem }
    var canUse: Bool { editor.canSave }

    /// Saves who had what. From here on it's a bill like any other.
    func use() throws {
        try editor.save()
        mail.finish(ask.id)
    }

    /// Takes the page away and leaves the bill as it was.
    func stop() { mail.finish(ask.id) }

    // MARK: Helpers

    private func keepSaid() {
        mail.setSaid(said, about: ask.id)
        fill()
    }

    private func fill() {
        let order = members.map(\.id)
        rows = zip(ids, saved).map { id, item in
            Row(id: id, title: item.title, amount: item.amount,
                members: Set(BillPicks.who(had: id, saved: item.memberIDs, ask: ask, said: said[id] ?? [:], members: order)),
                isOnPage: ask.lines.contains(id))
        }
        var items = editor.items
        for index in items.indices where rows.indices.contains(index) { items[index].members = rows[index].members }
        editor.items = items
    }
}
