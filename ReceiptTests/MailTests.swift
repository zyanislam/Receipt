import Foundation
import ImageIO
import SplitKit
import SwiftData
import Testing
@testable import Receipt

/// Stands in for the email service: keeps requests and notes every call.
private actor FakeService {
    var requests: [String: [String: Any]] = [:]
    var calls: [String] = []
    var bodies: [Data] = []
    var status = 200
    var isOffline = false

    func set(status: Int) { self.status = status }
    func set(offline: Bool) { isOffline = offline }
    func set(state: String, of id: String? = nil) {
        for key in requests.keys where id == nil || key == id { requests[key]!["state"] = state }
    }
    func clearCalls() { calls = [] }
    func isEmpty() -> Bool { requests.isEmpty }
    func states() -> [String] { requests.values.map { $0["state"] as! String }.sorted() }

    func answer(_ request: URLRequest) throws -> (Data, URLResponse) {
        if isOffline { throw URLError(.notConnectedToInternet) }
        let parts = request.url!.path().split(separator: "/").map(String.init)
        func reply(_ code: Int, _ body: Any = [String: Any]()) -> (Data, URLResponse) {
            (try! JSONSerialization.data(withJSONObject: body),
             HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil)!)
        }
        guard request.value(forHTTPHeaderField: "Authorization") == "Bearer \(MailTests.key)" else { return reply(401) }
        let action = parts.count > 3 ? parts[3] : ""
        if request.httpMethod != "GET" { calls.append(action.isEmpty ? request.httpMethod! : action) }
        if status != 200 { return reply(status) }

        switch (request.httpMethod!, action) {
        case ("GET", _):
            return reply(200, ["requests": requests.values.filter { ["open", "claimed", "confirmed"].contains($0["state"] as! String) }])
        case ("DELETE", _):
            requests = [:]
        case ("PUT", _):
            bodies.append(request.httpBody!)
            var body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
            body["id"] = parts[2]
            body["state"] = body["claimed"] as! Bool ? "claimed" : "open"
            if body["byLink"] as? Bool == true { body["canMail"] = false } else { body["mailedAt"] = 1_800_000_000_000 }
            body["createdAt"] = 1_800_000_000_000
            requests[parts[2]] = body
        case (_, "claim"): requests[parts[2]]!["state"] = "claimed"
        case (_, "confirm"): requests[parts[2]]!["state"] = "confirmed"
        case (_, "reject"): requests[parts[2]]!["state"] = "open"
        case (_, "link"): return reply(200, ["link": "https://mail.example.com/p/\(parts[2])"])
        case (_, "remind"): bodies.append(request.httpBody ?? Data())
        case (_, "recorded"): requests[parts[2]]!["state"] = "done"
        case (_, "close"): if requests[parts[2]]!["state"] as! String != "confirmed" { requests[parts[2]]!["state"] = "closed" }
        default: break
        }
        return reply(200)
    }
}

@MainActor
@Suite("Email")
struct MailTests {
    nonisolated static let key = "0123456789abcdef0123456789abcdef"

    let container: ModelContainer
    let people: PeopleService
    let hangouts: HangoutService
    let settings = AppSettings.ephemeral()
    let defaults = UserDefaults(suiteName: "receipt.mail.\(UUID().uuidString)")!
    let mail: MailService
    let me: Person, ana: Person, sam: Person
    let dinner: Hangout
    private let service = FakeService()

    /// Ana and Sam each owe Alex 300.
    init() async throws {
        container = try AppEnvironment.makeModelContainer(inMemory: true)
        people = PeopleService(context: container.mainContext)
        hangouts = HangoutService(context: container.mainContext, settings: settings)
        me = try people.ensureMe()
        try people.rename(me, to: "Alex")
        ana = try people.add(name: "Ana", email: " Ana@Example.com ")
        sam = try people.add(name: "Sam", email: "sam@example.com")
        dinner = try hangouts.create(title: "Dinner", date: .now, people: [me, ana, sam], currencyCode: "USD")
        try hangouts.save(ExpenseDraft(id: UUID(), title: "Food", total: Money(minor: 90_000), payerID: me.id,
                                       participantIDs: Set(dinner.memberIDs)), in: dinner)
        let service = service
        mail = MailService(context: container.mainContext, hangouts: hangouts, settings: settings, store: .inMemory(),
                           defaults: defaults) { try await service.answer($0) }
        try await mail.connect(code: "https://mail.example.com#\(Self.key)\n")
    }

    private func transfer(from person: Person) throws -> Transfer {
        try #require(try hangouts.calculate(dinner).get().transfers.first { $0.from.rawValue == person.id })
    }

    private var payments: [Payment] { dinner.payments ?? [] }

    @Test func aLinkNeedsNoAddressAndEmailsNobody() async throws {
        try people.setEmail("", of: ana)
        let link = try await mail.link(for: transfer(from: ana), in: dinner)
        #expect(await service.calls == ["PUT", "link"])
        #expect(link.message.hasPrefix("Hi Ana, your share of Dinner is \(dinner.formatter.string(Money(minor: 30_000)))."))
        let request = try #require(mail.requests.first)
        #expect(link.url.absoluteString == "https://mail.example.com/p/\(request.id.uuidString)")
        #expect(request.canMail == false && request.mailedDate == nil && request.createdDate != nil)

        #expect(try await mail.link(for: transfer(from: ana), in: dinner) == link, "the same page again")
        #expect(mail.requests.count == 1)
        #expect(await service.calls == ["PUT", "link", "link"])
    }

    @Test func aLinkKeepsTheirAddressOutUntilYouEmail() async throws {
        _ = try await mail.link(for: transfer(from: sam), in: dinner)
        let body = String(decoding: try #require(await service.bodies.first), as: UTF8.self)
        #expect(body.contains(#""byLink":true"#))
        #expect(!body.contains("sam@example.com"))
        try await mail.ask(transfer(from: sam), in: dinner)
        #expect(String(decoding: try #require(await service.bodies.last), as: UTF8.self) == #"{"email":"sam@example.com"}"#)
        #expect(mail.requests.count == 1)
    }

    @Test func aPaymentThroughALinkCountsOnceConfirmed() async throws {
        _ = try await mail.link(for: transfer(from: ana), in: dinner)
        await service.set(state: "claimed")
        await mail.refresh()
        #expect(payments.isEmpty)
        let claim = try #require(mail.toConfirm.first?.request)
        try await mail.confirm(claim)
        #expect(payments.map(\.id) == [claim.id])
    }

    @Test func sayingYouPaidWithALink() async throws {
        try hangouts.save(ExpenseDraft(id: UUID(), title: "Hotel", total: Money(minor: 300_000), payerID: sam.id,
                                       participantIDs: Set(dinner.memberIDs)), in: dinner)
        let mine = try transfer(from: me)
        let link = try await mail.link(for: mine, in: dinner)
        #expect(link.message.contains("I've paid you"))
        let claim = try #require(mail.claims(in: dinner).first)
        #expect(try await mail.link(for: claim, in: dinner) == link)

        await service.set(state: "open")
        await mail.refresh()
        await service.clearCalls()
        _ = try await mail.link(for: mine, in: dinner)
        #expect(await service.calls == ["claim", "link"], "after a \"not yet\", says it again")
    }

    @Test func anOlderServiceSaysItNeedsAnUpdate() async throws {
        for status in [400, 404] {
            await service.set(status: status)
            await #expect(throws: MailError.outdated) { try await mail.link(for: transfer(from: ana), in: dinner) }
        }
        #expect(mail.requests.isEmpty)
    }

    @Test func connectionCodes() {
        #expect(MailConnection(code: "https://a.workers.dev#\(Self.key)")?.key == Self.key)
        #expect(MailConnection(code: "http://localhost:8787#\(Self.key)") != nil)
        #expect(MailConnection(code: "http://a.workers.dev#\(Self.key)") == nil, "never unencrypted")
        #expect(MailConnection(code: "https://a.workers.dev") == nil)
        #expect(MailConnection(code: "https://a.workers.dev#short") == nil)
        #expect(MailConnection(code: "hello") == nil)
    }

    @Test func aWrongKeyIsNotKept() async throws {
        try mail.disconnect()
        await #expect(throws: MailError.wrongKey) {
            try await mail.connect(code: "https://mail.example.com#ffffffffffffffffffffffff")
        }
        #expect(!mail.isConnected)
    }

    @Test func emailAddresses() throws {
        #expect(ana.email == "ana@example.com")
        #expect(try EmailAddress.cleaned("  ") == nil)
        for bad in ["ana", "ana@", "ana@example", "a b@example.com", "a@b.com,c@d.com", "<a@b.com>"] {
            #expect(throws: MailError.badEmail) { try EmailAddress.cleaned(bad) }
        }
        #expect(throws: MailError.badEmail) { try people.add(name: "Bad", email: "nope") }
        try people.setEmail("", of: ana)
        #expect(ana.email == nil)
    }

    @Test func askingSendsOnlyWhatsNeeded() async throws {
        settings.paymentInstructions = "Cash please"
        try await mail.ask(transfer(from: ana), in: dinner)
        let body = try #require(try JSONSerialization.jsonObject(with: await service.bodies[0]) as? [String: Any])
        #expect(body["payerEmail"] as? String == "ana@example.com")
        #expect(body["amountText"] as? String == dinner.formatter.string(Money(minor: 30_000)))
        #expect(body["instructions"] as? String == "Cash please")
        #expect(body["claimed"] as? Bool == false)
        #expect(!String(describing: body).contains("sam@example.com"), "Sam isn't part of this payment")
        #expect(mail.request(for: try transfer(from: ana), kind: .settlement, in: dinner)?.state == .open)
        #expect(payments.isEmpty)
    }

    @Test func aClaimIsNotPaidUntilConfirmed() async throws {
        try await mail.ask(transfer(from: ana), in: dinner)
        await service.set(state: "claimed")
        await mail.refresh()
        #expect(mail.claims(in: dinner).count == 1)
        #expect(payments.isEmpty)
        #expect(hangouts.status(for: dinner).paid == 0)

        await service.set(state: "confirmed")
        await mail.refresh()
        #expect(payments.map(\.amountMinor) == [30_000])
        #expect(payments.first?.fromID == ana.id)
        #expect(hangouts.status(for: dinner).paid == 1)
        #expect(mail.requests.isEmpty)
        #expect(await service.states() == ["done"])
        await mail.refresh()
        #expect(payments.count == 1)
    }

    @Test func confirmingInTheAppWorksOfflineAndCatchesUp() async throws {
        try await mail.ask(transfer(from: ana), in: dinner)
        await service.set(state: "claimed")
        await mail.refresh()
        await service.set(offline: true)
        try await mail.confirm(try #require(mail.claims(in: dinner).first))
        #expect(payments.count == 1)
        #expect(mail.problem == .offline)

        await service.set(offline: false)
        await mail.refresh()
        #expect(await service.states() == ["done"])
        #expect(payments.count == 1)
        #expect(mail.problem == nil)
    }

    @Test func undoingBeforeTheServiceHearsDoesNotBringItBack() async throws {
        try await mail.ask(transfer(from: ana), in: dinner)
        await service.set(state: "claimed")
        await mail.refresh()
        await service.set(offline: true)
        try await mail.confirm(try #require(mail.claims(in: dinner).first))
        try hangouts.undo(try #require(payments.first))
        await service.set(offline: false)
        await mail.refresh()
        #expect(payments.isEmpty)
        #expect(mail.requests.isEmpty)
    }

    @Test func markingPaidByHandNeverCountsTwice() async throws {
        try await mail.ask(transfer(from: ana), in: dinner)
        try hangouts.checkOff(try transfer(from: ana), in: dinner)
        await service.set(state: "confirmed")
        await mail.refresh()
        #expect(payments.count == 1)
        #expect(await service.states() == ["done"])
    }

    @Test func markingPaidByHandClosesTheRequest() async throws {
        try await mail.ask(transfer(from: ana), in: dinner)
        try await mail.ask(transfer(from: sam), in: dinner)
        await service.set(state: "claimed", of: mail.requests.first { $0.payerID == sam.id }?.id.uuidString)
        try hangouts.checkOff(try transfer(from: ana), in: dinner)
        try hangouts.checkOff(try transfer(from: sam), in: dinner)
        await mail.refresh()
        #expect(await service.states() == ["closed", "closed"])
        #expect(payments.count == 2)
    }

    @Test func aChangedAmountClosesTheRequestButKeepsAClaim() async throws {
        try await mail.ask(transfer(from: ana), in: dinner)
        try await mail.ask(transfer(from: sam), in: dinner)
        await service.set(state: "claimed", of: mail.requests.first { $0.payerID == sam.id }?.id.uuidString)
        try hangouts.save(ExpenseDraft(id: UUID(), title: "Taxi", total: Money(minor: 9_000), payerID: me.id,
                                       participantIDs: Set(dinner.memberIDs)), in: dinner)
        await mail.refresh()
        #expect(await service.states() == ["claimed", "closed"])

        try await mail.confirm(try #require(mail.claims(in: dinner).first))
        #expect(try transfer(from: sam).amount == Money(minor: 3_000), "300 paid of 330")
    }

    @Test func whenYouPaidTheReceiverIsAsked() async throws {
        try hangouts.save(ExpenseDraft(id: UUID(), title: "Hotel", total: Money(minor: 300_000), payerID: ana.id,
                                       participantIDs: Set(dinner.memberIDs)), in: dinner)
        let mine = try transfer(from: me)
        #expect(mail.recipient(of: mine, in: dinner)?.id == ana.id)
        try await mail.ask(mine, in: dinner)
        #expect(mail.claims(in: dinner).count == 1)

        // Ana says it hasn't arrived, so you say it again.
        await service.set(state: "open")
        await mail.refresh()
        await service.clearCalls()
        try await mail.ask(mine, in: dinner)
        #expect(await service.calls == ["claim"])
        #expect(mail.claims(in: dinner).count == 1)
    }

    @Test func askingTwiceReminds() async throws {
        try await mail.ask(transfer(from: ana), in: dinner)
        try await mail.ask(transfer(from: ana), in: dinner)
        #expect(await service.calls == ["PUT", "remind"])
    }

    @Test func whatStopsAnEmail() async throws {
        let anas = try transfer(from: ana)
        await service.set(status: 409)
        await #expect(throws: MailError.stopped(name: "Ana")) { try await mail.ask(anas, in: dinner) }
        await service.set(status: 502)
        await #expect(throws: MailError.notSent) { try await mail.ask(anas, in: dinner) }
        await service.set(status: 200)
        try people.setEmail("", of: ana)
        await #expect(throws: MailError.noEmail(name: "Ana")) { try await mail.ask(anas, in: dinner) }
        try people.setEmail("ana@example.com", of: ana)
        try people.rename(me, to: PeopleService.defaultMyName)
        await #expect(throws: MailError.yourName) { try await mail.ask(anas, in: dinner) }
        #expect(mail.requests.isEmpty)
    }

    @Test func friendsAnswersAreNewsOnce() async throws {
        var popUps: [String] = []
        mail.onNews = { popUps += $0.map { $0.activity.text(in: $0.hangout) } }
        let amount = dinner.formatter.string(Money(minor: 30_000))
        try await mail.ask(transfer(from: ana), in: dinner)
        #expect(mail.newCount == 0)

        await service.set(state: "claimed")
        await mail.refresh()
        await mail.refresh()
        #expect(popUps == ["Ana says they paid you \(amount)"])
        #expect(mail.toConfirm.count == 1)
        #expect(mail.updates.isEmpty, "it's listed once, as something to confirm")
        #expect(mail.newCount == 1)

        // Reading doesn't answer it. Confirming does, and your own answer isn't news.
        mail.activity.markRead()
        #expect(mail.newCount == 1)
        try await mail.confirm(try #require(mail.toConfirm.first?.request))
        #expect(mail.newCount == 0)
        #expect(mail.updates.count == 1)
        #expect(popUps.count == 1)
    }

    @Test func youHearWhenYourPaymentIsConfirmedOrMissing() async throws {
        var popUps: [String] = []
        mail.onNews = { popUps += $0.map { $0.activity.text(in: $0.hangout) } }
        try hangouts.save(ExpenseDraft(id: UUID(), title: "Hotel", total: Money(minor: 300_000), payerID: ana.id,
                                       participantIDs: Set(dinner.memberIDs)), in: dinner)
        let mine = try transfer(from: me)
        let amount = dinner.formatter.string(mine.amount)
        try await mail.ask(mine, in: dinner)
        #expect(popUps.isEmpty, "you said it yourself")
        #expect(mail.toConfirm.isEmpty, "it's Ana's to confirm")

        await service.set(state: "open")
        await mail.refresh()
        try await mail.ask(mine, in: dinner)
        await service.set(state: "confirmed")
        await mail.refresh()
        #expect(popUps == ["Ana hasn't got your \(amount) yet", "Ana got your \(amount)"])
        #expect(mail.newCount == 2)
        mail.activity.markRead()
        #expect(mail.newCount == 0)
        #expect(ActivityLog(defaults: defaults).items.count == 2, "kept for next time")
    }

    private var sample: SampleData {
        SampleData(context: container.mainContext, people: people, hangouts: hangouts, mail: mail)
    }

    @Test func theSampleHasAPaymentToConfirmAndEmailsNobody() async throws {
        var popUps = 0
        mail.onNews = { popUps += $0.count }
        await service.clearCalls()
        let hangout = try sample.add()
        #expect(popUps == 1)
        #expect(mail.toConfirm.map(\.hangout.id) == [SampleData.hangoutID])
        await mail.refresh()
        #expect(mail.toConfirm.count == 1, "checking for answers keeps it")

        try await mail.confirm(try #require(mail.toConfirm.first?.request))
        #expect(mail.toConfirm.isEmpty)
        #expect(hangouts.status(for: hangout).paid == 2)

        try sample.add()
        try await mail.reject(try #require(mail.toConfirm.first?.request))
        #expect(mail.toConfirm.isEmpty)
        #expect(await service.calls.isEmpty)
    }

    @Test func removingTheSampleLeavesYourDataAlone() async throws {
        let context = container.mainContext
        let peopleBefore = Set(try context.fetch(FetchDescriptor<Person>()).map(\.id))
        try await mail.ask(transfer(from: ana), in: dinner)
        try sample.add()
        try sample.add()
        #expect(try context.fetchCount(FetchDescriptor<Hangout>()) == 2, "adding again starts afresh")
        try sample.remove()
        #expect(try context.fetch(FetchDescriptor<Hangout>()).map(\.id) == [dinner.id])
        #expect(Set(try context.fetch(FetchDescriptor<Person>()).map(\.id)) == peopleBefore)
        #expect(mail.requests.count == 1, "your own request is still there")

        // A sample friend you used yourself stays, archived, so your hangout still adds up.
        try sample.add()
        let rafi = try #require(try context.fetch(FetchDescriptor<Person>()).first { $0.id == SampleData.friendIDs[0] })
        let own = try hangouts.create(title: "Mine", date: .now, people: [me, rafi])
        try sample.remove()
        #expect(own.orderedPeople.count == 2)
        #expect(rafi.isArchived)
        try sample.add()
        #expect(!rafi.isArchived)
        #expect(try context.fetchCount(FetchDescriptor<Person>()) == peopleBefore.count + 3)
    }

    @Test func deletingOnlineKeepsConfirmedPayments() async throws {
        try await mail.ask(transfer(from: ana), in: dinner)
        await service.set(state: "confirmed")
        try await mail.deleteEverythingOnline()
        #expect(payments.count == 1)
        #expect(await service.isEmpty())
    }

    @Test func requestsAreRememberedUntilDisconnected() async throws {
        try await mail.ask(transfer(from: ana), in: dinner)
        let code = try #require(MailConnection(code: "https://mail.example.com#\(Self.key)"))
        func reopened() -> MailService {
            MailService(context: container.mainContext, hangouts: hangouts, settings: settings, store: .inMemory(code), defaults: defaults)
        }
        #expect(reopened().requests.count == 1)
        try mail.disconnect()
        #expect(reopened().requests.isEmpty)
    }
}

private final class BundleMarker {}

@MainActor
@Suite("Migration")
struct MigrationTests {
    /// Databases made by older versions of the app open with everything in them.
    @Test(arguments: ["store-v1", "store-v2", "store-v3", "store-v4", "store-v5", "store-v6", "store-v7"]) func olderStoresStillOpen(name: String) throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        // In the test bundle on an iPhone; next to this file in the Mac test script.
        let fixture = Bundle(for: BundleMarker.self).url(forResource: name, withExtension: "store")
            ?? URL(filePath: #filePath).resolvingSymlinksInPath().deletingLastPathComponent()
                .appending(path: "Fixtures/\(name).store")
        let url = folder.appending(path: "copy.store")
        try FileManager.default.copyItem(at: fixture, to: url)

        let container = try AppEnvironment.makeModelContainer(url: url)
        let context = container.mainContext
        let dinner = try #require(try context.fetch(FetchDescriptor<Hangout>()).first)
        #expect(dinner.title == "Old dinner")
        #expect(dinner.orderedPeople.map(\.name) == ["Alex", "Ana"])
        #expect(dinner.orderedPeople.map(\.email) == [nil, name == "store-v1" ? nil : "ana@example.com"])
        #expect(dinner.orderedPeople.map { $0.photo?.count } == [nil, ["store-v3", "store-v4", "store-v5", "store-v6", "store-v7"].contains(name) ? 3 : nil])
        #expect(dinner.receipts?.map(\.merchant) == (["store-v4", "store-v5", "store-v6", "store-v7"].contains(name) ? ["Old cafe"] : []))
        #expect(dinner.orderedPeople.first?.isMe == true)
        #expect(dinner.orderedExpenses.first?.participantIDs.count == 2)
        #expect(dinner.orderedExpenses.first?.coPayers.values.map { $0 } == (["store-v5", "store-v6", "store-v7"].contains(name) ? [20_000] : []))
        let hadIt = name == "store-v7" ? [dinner.memberIDs[1]] : []
        #expect(dinner.orderedExpenses.first?.itemDrafts == (["store-v6", "store-v7"].contains(name) ? [ItemDraft(title: "Kacchi", amount: Money(minor: 85_000), memberIDs: hadIt)] : []))
        #expect(dinner.orderedExpenses.first?.itemsDecide == (name == "store-v7"), "older scans keep the parts they stored")
        #expect(dinner.orderedExpenses.first?.bill == nil, "it was in the hangout's currency")
        #expect(dinner.orderedExpenses.first?.rules?.first?.amountMinor == 5_000)
        #expect(dinner.payments?.first?.method == "Cash")
        #expect(try context.fetch(FetchDescriptor<FriendGroup>()).first?.people.count == 1)

        try PeopleService(context: context).setEmail("ana@example.com", of: dinner.orderedPeople[1])
        #expect(try HangoutService(context: context).calculate(dinner).get().transfers.count == 1)
    }
}

@MainActor
@Suite("Photos")
struct PhotoTests {
    /// A wide picture, left half red and right half blue, with a location in its metadata.
    private func picture(width: Int = 1200, height: Int = 600) throws -> Data {
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
        context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: width / 2, y: 0, width: width - width / 2, height: height))
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
        let gps = [kCGImagePropertyGPSLatitude: 23.75, kCGImagePropertyGPSLatitudeRef: "N"] as [CFString: Any]
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), [kCGImagePropertyGPSDictionary: gps] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    private func properties(_ data: Data) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    @Test func photosAreSmallSquaresWithoutALocation() throws {
        let original = try picture()
        #expect(try properties(original)[kCGImagePropertyGPSDictionary] != nil)
        for source in [original, try picture(width: 90, height: 160)] {
            let photo = try #require(PhotoData.profile(from: source))
            let result = try properties(photo)
            #expect(result[kCGImagePropertyPixelWidth] as? Int == PhotoData.side)
            #expect(result[kCGImagePropertyPixelHeight] as? Int == PhotoData.side)
            #expect(result[kCGImagePropertyGPSDictionary] == nil)
            #expect(photo.count < 100_000)
        }
        #expect(PhotoData.profile(from: Data("not a picture".utf8)) == nil)
    }

    @Test func photosAreSavedRemovedAndBackedUp() throws {
        let phone = try ImportTests.Store()
        try phone.people.ensureMe()
        let ana = try phone.people.add(name: "Ana", photo: picture())
        #expect(ana.photo != nil)
        #expect(throws: ServiceError.notAPhoto) { try phone.people.setPhoto(Data([1, 2, 3]), of: ana) }
        #expect(ana.photo != nil, "a bad picture doesn't replace a good one")

        let other = try ImportTests.Store()
        try other.importer.restore(other.importer.read(phone.export.json()), mode: .replace)
        let copy = try other.container.mainContext.fetch(FetchDescriptor<Person>()).first { $0.id == ana.id }
        #expect(copy?.photo != nil)

        try phone.people.setPhoto(nil, of: ana)
        #expect(ana.photo == nil)
    }
}
