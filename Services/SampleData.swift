import Foundation
import SplitKit
import SwiftData

/// A made-up hangout for trying the app: three friends, two expenses, an exception, a payment, and one
/// friend who says they've paid. It has fixed ids, so removing it can't touch anything of yours.
/// It stays on this iPhone: nobody is emailed.
@MainActor
final class SampleData {
    static let hangoutID = UUID(uuidString: "5A3B1E00-0000-4000-8000-000000000001")!
    static let friendIDs = (2...4).map { UUID(uuidString: "5A3B1E00-0000-4000-8000-00000000000\($0)")! }

    private let context: ModelContext
    private let people: PeopleService
    private let hangouts: HangoutService
    private let mail: MailService

    init(context: ModelContext, people: PeopleService, hangouts: HangoutService, mail: MailService) {
        self.context = context
        self.people = people
        self.hangouts = hangouts
        self.mail = mail
    }

    /// Starts afresh if it's already there.
    @discardableResult
    func add() throws -> Hangout {
        try remove()
        let me = try people.ensureMe()
        let names = [String(localized: "Rafi (sample)"), String(localized: "Nadia (sample)"), String(localized: "Tanvir (sample)")]
        let friends = try zip(Self.friendIDs, names).map { id, name in
            // Left over (archived) when you added a sample friend to a hangout of your own.
            if let existing = try person(id) {
                try people.restore(existing)
                return existing
            }
            let friend = try people.add(name: name)
            friend.id = id
            return friend
        }
        let (rafi, nadia, tanvir) = (friends[0], friends[1], friends[2])

        let hangout = try hangouts.create(title: String(localized: "Sample dinner"), date: .now, people: [me] + friends)
        hangout.id = Self.hangoutID
        let unit = (0..<hangout.formatter.exponent).reduce(Int64(1)) { value, _ in value * 10 }
        // A dinner for four is 4,000 taka, but not 4,000 dollars.
        let isStrong = ["USD", "EUR", "GBP", "CHF", "CAD", "AUD", "NZD", "SGD"].contains(hangout.currencyCode)
        func money(_ major: Int64) -> Money { Money(minor: major * unit / (isStrong ? 25 : 1)) }
        let everyone = Set(hangout.memberIDs)
        try hangouts.save(ExpenseDraft(id: UUID(), title: String(localized: "Dinner"), total: money(4_000), payerID: me.id,
                                       participantIDs: everyone,
                                       memberRules: [tanvir.id: MemberRules(share: .fixed(money(700)))]), in: hangout)
        try hangouts.save(ExpenseDraft(id: UUID(), title: String(localized: "Dessert"), total: money(600), payerID: nadia.id,
                                       participantIDs: everyone), in: hangout)

        if let transfer = try owed(by: tanvir, in: hangout) { try hangouts.checkOff(transfer, in: hangout) }
        if let transfer = try owed(by: rafi, in: hangout) { mail.addSampleClaim(transfer, in: hangout) }
        return hangout
    }

    /// Removes the hangout and its made-up friends. Friends you've since added to your own hangouts are archived instead.
    func remove() throws {
        mail.removeSampleClaim()
        let id = Self.hangoutID
        for hangout in try context.fetch(FetchDescriptor<Hangout>(predicate: #Predicate { $0.id == id })) {
            try hangouts.delete(hangout)
        }
        for id in Self.friendIDs {
            guard let friend = try person(id) else { continue }
            let isUsed = try context.fetch(FetchDescriptor<Membership>()).contains { $0.person?.id == id && $0.hangout != nil }
            if isUsed { try people.archive(friend) } else { context.delete(friend) }
        }
        try context.save()
    }

    private func person(_ id: UUID) throws -> Person? {
        try context.fetch(FetchDescriptor<Person>(predicate: #Predicate { $0.id == id })).first
    }

    private func owed(by person: Person, in hangout: Hangout) throws -> Transfer? {
        try hangouts.calculate(hangout).get().transfers.first { $0.from.rawValue == person.id }
    }
}
