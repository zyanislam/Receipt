import Foundation
import SwiftData

/// Restores a JSON backup made by `ExportService`.
@MainActor
final class ImportService {
    enum Mode: Sendable {
        /// Adds what isn't here yet. Anything already here (same id) is left alone.
        case merge
        /// Deletes everything here first, then restores the backup.
        case replace
    }

    struct Summary: Equatable {
        var peopleAdded = 0
        var groupsAdded = 0
        var hangoutsAdded = 0
        var hangoutsSkipped = 0
    }

    enum ImportError: LocalizedError, Equatable {
        case unreadable
        case unsupportedVersion(Int)
        case broken(String)

        var errorDescription: String? {
            switch self {
            case .unreadable:
                String(localized: "This file isn't a Receipt backup.")
            case .unsupportedVersion(let version):
                String(localized: "This backup is from a newer version of Receipt (format \(version)). Update the app first.")
            case .broken(let reason):
                String(localized: "This backup is damaged: \(reason)")
            }
        }
    }

    private let context: ModelContext
    private let people: PeopleService

    init(context: ModelContext, people: PeopleService) {
        self.context = context
        self.people = people
    }

    /// Reads and checks a backup without changing anything.
    func read(_ data: Data) throws -> ExportArchive {
        guard let archive = try? ExportService.decoder().decode(ExportArchive.self, from: data) else {
            throw ImportError.unreadable
        }
        guard (1...ExportArchive.currentVersion).contains(archive.version) else { throw ImportError.unsupportedVersion(archive.version) }
        try validate(archive)
        return archive
    }

    @discardableResult
    func restore(_ archive: ExportArchive, mode: Mode) throws -> Summary {
        try validate(archive)
        if mode == .replace { try deleteEverything() }

        var summary = Summary()
        let existingPeople = Dictionary(
            uniqueKeysWithValues: try context.fetch(FetchDescriptor<Person>()).map { ($0.id, $0) }
        )
        let localMe = existingPeople.values.first(where: \.isMe)

        // People. The backup's "me" becomes this phone's "me" when there already is one.
        var personByID: [UUID: Person] = [:]
        for record in archive.people {
            if record.isMe, let localMe {
                personByID[record.id] = localMe
            } else if let existing = existingPeople[record.id] {
                personByID[record.id] = existing
            } else {
                let person = Person(name: record.name, emoji: record.emoji, colorSeed: Int.random(in: 0..<1000), isMe: record.isMe)
                person.id = record.id
                person.isArchived = record.isArchived
                // A damaged address isn't worth refusing the whole backup for.
                person.email = try? EmailAddress.cleaned(record.email ?? "")
                // Made afresh, so a file from elsewhere can't bring in anything but a small picture.
                person.photo = record.photo.flatMap(PhotoData.profile)
                context.insert(person)
                personByID[record.id] = person
                summary.peopleAdded += 1
            }
        }
        func localID(_ id: UUID) -> UUID { personByID[id]?.id ?? id }

        // Groups.
        let existingGroups = Set(try context.fetch(FetchDescriptor<FriendGroup>()).map(\.id))
        for record in archive.groups where !existingGroups.contains(record.id) {
            let group = FriendGroup(name: record.name)
            group.id = record.id
            context.insert(group)
            for (index, memberID) in record.memberIDs.enumerated() {
                guard let person = personByID[memberID] else { continue }
                context.insert(GroupMembership(person: person, group: group, sortIndex: index))
            }
            summary.groupsAdded += 1
        }

        // Hangouts, with everything in them.
        let existingHangouts = Set(try context.fetch(FetchDescriptor<Hangout>()).map(\.id))
        for record in archive.hangouts {
            guard !existingHangouts.contains(record.id) else {
                summary.hangoutsSkipped += 1
                continue
            }
            let hangout = Hangout(title: record.title, date: record.date, currencyCode: record.currencyCode,
                                  roundingUnitMinor: record.roundingUnitMinor)
            hangout.id = record.id
            hangout.settlementStyle = record.settlementStyle
            hangout.note = record.note
            hangout.isArchived = record.isArchived
            context.insert(hangout)

            for (index, memberID) in record.memberIDs.enumerated() {
                guard let person = personByID[memberID] else { continue }
                context.insert(Membership(person: person, hangout: hangout, sortIndex: index))
            }
            for rule in record.rules {
                let stored = makeRule(rule, scope: .hangout, localID: localID)
                stored.hangout = hangout
                context.insert(stored)
            }
            for (index, item) in record.expenses.enumerated() {
                let expense = Expense(title: item.title, totalMinor: item.totalMinor, payerID: localID(item.payerID),
                                      participantIDs: item.participantIDs.map(localID), sortIndex: index)
                expense.id = item.id
                expense.coPayers = Dictionary((item.coPayers ?? []).map { (localID($0.id), $0.amountMinor) }) { $0 + $1 }
                expense.itemsDecide = item.itemsDecide ?? false
                expense.billCurrencyCode = item.billCurrencyCode
                expense.billTotalMinor = item.billTotalMinor
                expense.subtotalMinor = item.subtotalMinor
                expense.taxBasisPoints = item.taxBasisPoints
                expense.tipBasisPoints = item.tipBasisPoints
                expense.hangout = hangout
                context.insert(expense)
                for rule in item.rules {
                    let stored = makeRule(rule, scope: .expense, localID: localID)
                    stored.expense = expense
                    context.insert(stored)
                }
                for (index, line) in (item.items ?? []).enumerated() {
                    let stored = ExpenseItem(title: line.title, amountMinor: line.amountMinor, sortIndex: index,
                                             memberIDs: (line.memberIDs ?? []).map(localID))
                    stored.expense = expense
                    context.insert(stored)
                }
            }
            for item in record.payments {
                let payment = Payment(fromID: localID(item.fromID), toID: localID(item.toID), amountMinor: item.amountMinor,
                                      kind: Payment.Kind(rawValue: item.kind) ?? .settlement)
                payment.id = item.id
                payment.method = item.method
                payment.note = item.note
                payment.paidAt = item.paidAt
                payment.hangout = hangout
                context.insert(payment)
            }
            for item in record.receipts ?? [] {
                let receipt = ReceiptRecord(merchant: item.merchant, text: item.text, totalMinor: item.totalMinor)
                receipt.id = item.id
                receipt.scannedAt = item.scannedAt
                receipt.expenseID = item.expenseID
                receipt.photo = item.photo.flatMap(ReceiptReader.image).flatMap(PhotoData.receipt)
                receipt.hangout = hangout
                context.insert(receipt)
            }
            summary.hangoutsAdded += 1
        }

        try context.save()
        try people.ensureMe()
        return summary
    }

    // MARK: Helpers

    private func makeRule(_ record: ExportArchive.RuleRecordExport, scope: RuleRecord.Scope, localID: (UUID) -> UUID) -> RuleRecord {
        let rule = RuleRecord(kind: RuleRecord.Kind(rawValue: record.kind) ?? .excluded, scope: scope, memberID: localID(record.memberID))
        rule.amountMinor = record.amountMinor
        rule.title = record.title
        rule.weightHundredths = record.weightHundredths
        rule.covererID = record.covererID.map(localID)
        rule.trackIOU = record.trackIOU
        return rule
    }

    private func deleteEverything() throws {
        for hangout in try context.fetch(FetchDescriptor<Hangout>()) { context.delete(hangout) }
        for group in try context.fetch(FetchDescriptor<FriendGroup>()) { context.delete(group) }
        for person in try context.fetch(FetchDescriptor<Person>()) { context.delete(person) }
        try context.save()
    }

    /// Every id a hangout refers to must be one of its members, so a bad file can't corrupt the store.
    private func validate(_ archive: ExportArchive) throws {
        let people = Set(archive.people.map(\.id))
        guard people.count == archive.people.count else { throw ImportError.broken(String(localized: "a person appears twice.")) }
        guard archive.people.filter(\.isMe).count <= 1 else { throw ImportError.broken(String(localized: "more than one person is you.")) }
        guard Set(archive.hangouts.map(\.id)).count == archive.hangouts.count else {
            throw ImportError.broken(String(localized: "a hangout appears twice."))
        }

        for group in archive.groups where !group.memberIDs.allSatisfy(people.contains) {
            throw ImportError.broken(String(localized: "the group \(group.name) has someone who isn't in the backup."))
        }
        for hangout in archive.hangouts {
            let members = Set(hangout.memberIDs)
            func check(_ ok: Bool) throws {
                if !ok { throw ImportError.broken(String(localized: "\(hangout.title) refers to someone who isn't in it.")) }
            }
            try check(members.isSubset(of: people) && members.count == hangout.memberIDs.count)
            let rules = hangout.rules + hangout.expenses.flatMap(\.rules)
            try check(rules.allSatisfy { members.contains($0.memberID) && ($0.covererID.map(members.contains) ?? true) })
            try check(rules.allSatisfy { RuleRecord.Kind(rawValue: $0.kind) != nil })
            for expense in hangout.expenses {
                try check(members.contains(expense.payerID) && Set(expense.participantIDs).isSubset(of: members))
                let others = expense.coPayers ?? []
                try check(others.allSatisfy { members.contains($0.id) && $0.id != expense.payerID && $0.amountMinor >= 0 })
                if others.contains(where: { $0.amountMinor > expense.totalMinor }) || others.map(\.amountMinor).reduce(0, +) > expense.totalMinor {
                    throw ImportError.broken(String(localized: "\(hangout.title) has payments that don't add up."))
                }
                try check((expense.items ?? []).allSatisfy { Set($0.memberIDs ?? []).isSubset(of: members) })
                if (expense.items ?? []).contains(where: { $0.amountMinor < 0 }) {
                    throw ImportError.broken(String(localized: "\(hangout.title) has a negative amount."))
                }
                let hasCurrency = expense.billCurrencyCode.map { $0.wholeMatch(of: /[A-Z]{3}/) != nil }
                if hasCurrency == false || (hasCurrency == nil) != (expense.billTotalMinor == nil) || (expense.billTotalMinor ?? 1) <= 0 {
                    throw ImportError.broken(String(localized: "\(hangout.title) has a bill in another currency that doesn't make sense."))
                }
                if expense.totalMinor < 0 { throw ImportError.broken(String(localized: "\(hangout.title) has a negative amount.")) }
            }
            for payment in hangout.payments {
                try check(members.contains(payment.fromID) && members.contains(payment.toID))
                if payment.amountMinor <= 0 { throw ImportError.broken(String(localized: "\(hangout.title) has an empty payment.")) }
            }
        }
    }
}
