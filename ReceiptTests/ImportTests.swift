import Foundation
import SplitKit
import SwiftData
import Testing
@testable import Receipt

@MainActor
@Suite("Import")
struct ImportTests {
    /// One phone's worth of services.
    @MainActor
    struct Store {
        let container: ModelContainer
        let people: PeopleService
        let hangouts: HangoutService
        let export: ExportService
        let importer: ImportService

        init() throws {
            container = try AppEnvironment.makeModelContainer(inMemory: true)
            people = PeopleService(context: container.mainContext)
            hangouts = HangoutService(context: container.mainContext)
            export = ExportService(context: container.mainContext, hangouts: hangouts)
            importer = ImportService(context: container.mainContext, people: people)
        }

        func count<T: PersistentModel>(_ type: T.Type) throws -> Int {
            try container.mainContext.fetchCount(FetchDescriptor<T>())
        }
    }

    let original: Store
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// A store with rules, a payment, an IOU payment, a group and an archived person.
    init() throws {
        original = try Store()
        let me = try original.people.ensureMe()
        try original.people.rename(me, to: "Alex")
        let ana = try original.people.add(name: "Ana")
        let rafi = try original.people.add(name: "Rafi")
        let sam = try original.people.add(name: "Sam")
        try original.people.saveGroup(nil, name: "Uni", people: [ana, rafi])

        let dinner = try original.hangouts.create(title: "Dinner", date: now, people: [me, ana, rafi, sam], currencyCode: "USD")
        try original.hangouts.save(ExpenseDraft(
            id: UUID(), title: "Dinner", total: Money(minor: 120_000), payerID: me.id,
            participantIDs: Set(dinner.memberIDs),
            memberRules: [
                ana.id: MemberRules(extras: [.init(title: "Cocktail", amount: Money(minor: 2_000))]),
                sam.id: MemberRules(coveredBy: rafi.id, trackIOU: true),
            ],
            calculator: .init(subtotal: Money(minor: 100_000), taxBasisPoints: 1000, tipBasisPoints: 1000)
        ), in: dinner)
        try original.hangouts.saveHangoutRules(MemberRules(share: .weight(hundredths: 150)), for: rafi.id, in: dinner)
        try original.hangouts.record(PaymentDraft(from: ana.id, to: me.id, amount: Money(minor: 5_000), method: "Cash"), in: dinner)
        let iou = try #require(try original.hangouts.calculate(dinner).get().ious.first)
        try original.hangouts.checkOff(iou, kind: .iou, in: dinner)

        let cab = try original.hangouts.create(title: "Cab", date: now.addingTimeInterval(3600), people: [me, ana], currencyCode: "EUR")
        try original.hangouts.save(ExpenseDraft(id: UUID(), title: "Cab", total: Money(minor: 3_000), payerID: ana.id,
                                                participantIDs: Set(cab.memberIDs)), in: cab)
        try original.people.archive(sam)
    }

    @Test func restoringOnANewPhoneGivesTheSameData() throws {
        let data = try original.export.json(now: now)
        let phone = try Store()
        let summary = try phone.importer.restore(try phone.importer.read(data), mode: .replace)

        #expect(summary == .init(peopleAdded: 4, groupsAdded: 1, hangoutsAdded: 2, hangoutsSkipped: 0))
        #expect(try phone.export.json(now: now) == data)

        let dinner = try #require(try phone.container.mainContext.fetch(FetchDescriptor<Hangout>()).first { $0.title == "Dinner" })
        let originalDinner = try #require(try original.container.mainContext.fetch(FetchDescriptor<Hangout>()).first { $0.title == "Dinner" })
        #expect(try phone.hangouts.calculate(dinner).get() == (try original.hangouts.calculate(originalDinner).get()))
    }

    @Test func replacingDeletesWhatWasThere() throws {
        let data = try original.export.json(now: now)
        let phone = try Store()
        let me = try phone.people.ensureMe()
        let zoe = try phone.people.add(name: "Zoe")
        try phone.hangouts.create(title: "Old", date: now, people: [me, zoe], currencyCode: "USD")

        try phone.importer.restore(try phone.importer.read(data), mode: .replace)
        #expect(try phone.count(Hangout.self) == 2)
        #expect(try phone.container.mainContext.fetch(FetchDescriptor<Person>()).map(\.name).sorted() == ["Alex", "Ana", "Rafi", "Sam"])
        #expect(try phone.container.mainContext.fetchCount(FetchDescriptor<Person>(predicate: #Predicate { $0.isMe })) == 1)
    }

    @Test func mergingSkipsWhatIsAlreadyHere() throws {
        let data = try original.export.json(now: now)
        let summary = try original.importer.restore(try original.importer.read(data), mode: .merge)

        #expect(summary == .init(peopleAdded: 0, groupsAdded: 0, hangoutsAdded: 0, hangoutsSkipped: 2))
        #expect(try original.count(Person.self) == 4)
        #expect(try original.count(Expense.self) == 2)
        #expect(try original.count(Payment.self) == 2)
    }

    @Test func mergingIntoAnotherPhoneKeepsOneMe() throws {
        let data = try original.export.json(now: now)
        let phone = try Store()
        let localMe = try phone.people.ensureMe()

        let summary = try phone.importer.restore(try phone.importer.read(data), mode: .merge)
        #expect(summary.peopleAdded == 3, "the backup's 'me' is this phone's 'me'")
        #expect(try phone.container.mainContext.fetchCount(FetchDescriptor<Person>(predicate: #Predicate { $0.isMe })) == 1)

        let dinner = try #require(try phone.container.mainContext.fetch(FetchDescriptor<Hangout>()).first { $0.title == "Dinner" })
        #expect(dinner.orderedPeople.first?.id == localMe.id)
        #expect(dinner.expenses?.first?.payerID == localMe.id)
        let result = try phone.hangouts.calculate(dinner).get()
        #expect(result.paid[MemberID(localMe.id)] == Money(minor: 120_000))
    }

    @Test func datesSurviveRepeatedRoundTrips() {
        for _ in 0..<2000 {
            let date = Date(timeIntervalSince1970: Double.random(in: 0...4_000_000_000))
            let text = ExportService.dateString(date)
            let back = ExportService.date(from: text)
            #expect(back.map(ExportService.dateString) == text)
            // Rounded to the millisecond, plus room for floating-point error on dates far from 1970.
            #expect(abs((back?.timeIntervalSince1970 ?? 0) - date.timeIntervalSince1970) <= 0.0005 + 1e-6)
        }
        #expect(ExportService.dateString(Date(timeIntervalSince1970: 1_800_000_000)) == "2027-01-15T08:00:00.000Z")
        #expect(ExportService.date(from: "2027-01-15T08:00:00Z") == Date(timeIntervalSince1970: 1_800_000_000))
    }

    @Test func badFilesChangeNothing() throws {
        let phone = try Store()
        try phone.people.ensureMe()

        #expect(throws: ImportService.ImportError.unreadable) { try phone.importer.read(Data("not json".utf8)) }

        var archive = try original.export.archive(now: now)
        archive.version = ExportArchive.currentVersion + 1
        #expect(throws: ImportService.ImportError.unsupportedVersion(ExportArchive.currentVersion + 1)) {
            try phone.importer.read(try ExportService.encoder().encode(archive))
        }

        var broken = try original.export.archive(now: now)
        broken.hangouts[0].expenses[0].payerID = UUID()
        #expect(throws: ImportService.ImportError.self) { try phone.importer.restore(broken, mode: .replace) }

        var orphan = try original.export.archive(now: now)
        orphan.hangouts[0].memberIDs.append(UUID())
        #expect(throws: ImportService.ImportError.self) { try phone.importer.restore(orphan, mode: .merge) }

        #expect(try phone.count(Person.self) == 1)
        #expect(try phone.count(Hangout.self) == 0)
    }

    @Test func version1BackupsStillImport() throws {
        var old = try original.export.archive(now: now)
        old.version = 1
        old.people = old.people.map { var person = $0; person.email = nil; return person }
        let data = try ExportService.encoder().encode(old)
        #expect(!String(decoding: data, as: UTF8.self).contains("email"), "looks like a version 1 file")
        let phone = try Store()
        try phone.importer.restore(phone.importer.read(data), mode: .replace)
        #expect(try phone.count(Hangout.self) == original.count(Hangout.self))
    }

    @Test func emailsAreInBackups() throws {
        let person = try original.people.add(name: "Mail", email: "mail@example.com")
        let phone = try Store()
        try phone.importer.restore(phone.importer.read(original.export.json(now: now)), mode: .replace)
        let copy = try phone.container.mainContext.fetch(FetchDescriptor<Person>()).first { $0.id == person.id }
        #expect(copy?.email == "mail@example.com")
    }
}
