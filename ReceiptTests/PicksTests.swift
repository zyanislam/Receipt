import Foundation
import SplitKit
import SwiftData
import Testing
@testable import Receipt

/// Stands in for the service: keeps bills, and answers the way server/src/book.ts does.
private actor FakeBills {
    var bills: [String: [String: Any]] = [:]
    var bodies: [String] = []
    var calls: [String] = []
    var status = 200
    var knowsBills = true
    private var clock = 1_800_000_000_000.0

    func set(status: Int) { self.status = status }
    func forgetHowBillsWork() { knowsBills = false }
    func ids() -> [String] { bills.keys.sorted() }

    func answer(as person: UUID, _ titles: [String]) {
        for (id, bill) in bills {
            let lines = (bill["lines"] as! [[String: Any]]).filter { titles.contains($0["title"] as! String) }.map { $0["id"] as! String }
            clock += 1000
            var answers = (bill["answers"] as? [[String: Any]] ?? []).filter { $0["person"] as! String != person.uuidString.lowercased() }
            answers.append(["person": person.uuidString.lowercased(), "lines": lines, "at": clock])
            bills[id]!["answers"] = answers
        }
    }

    func reply(to request: URLRequest) throws -> (Data, URLResponse) {
        let parts = request.url!.path().split(separator: "/").map(String.init)
        func reply(_ code: Int, _ body: Any = [String: Any]()) -> (Data, URLResponse) {
            (try! JSONSerialization.data(withJSONObject: body), HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil)!)
        }
        if status == 0 { throw URLError(.notConnectedToInternet) }
        if status != 200 { return reply(status) }
        if parts[1] == "requests" {
            if request.httpMethod == "DELETE" { bills = [:] }
            let list = bills.map { id, bill -> [String: Any] in
                let people = (bill["people"] as! [[String: Any]]).filter { $0["isOwner"] as! Bool == false }.map { ($0["id"] as! String).lowercased() }
                let lines = (bill["lines"] as! [[String: Any]]).map { $0["id"] as! String }
                let answers = (bill["answers"] as? [[String: Any]] ?? []).map { answer in
                    answer.merging(["lines": (answer["lines"] as! [String]).filter(lines.contains)]) { $1 }
                }
                return ["id": id.lowercased(), "people": people, "lines": lines, "answers": answers]
            }
            return reply(200, knowsBills ? ["requests": [Any](), "bills": list] : ["requests": [Any]()])
        }
        guard knowsBills else { return reply(404) }
        let id = parts[2]
        calls.append(parts.count > 3 ? parts[3] : request.httpMethod!)
        if request.httpMethod == "PUT" {
            bodies.append(String(decoding: request.httpBody!, as: UTF8.self))
            var bill = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
            bill["answers"] = bills[id]?["answers"]
            bills[id] = bill
            return reply(200, ["link": "https://mail.example.com/b/\(id)/sig"])
        }
        if parts[3] == "close" { bills[id] = nil }
        return reply(200)
    }
}

@MainActor
@Suite("Friends pick their items")
struct PicksTests {
    let container: ModelContainer
    let people: PeopleService
    let hangouts: HangoutService
    let settings = AppSettings.ephemeral()
    let defaults = UserDefaults(suiteName: "receipt.picks.\(UUID().uuidString)")!
    let mail: MailService
    let me: Person, ana: Person, rafi: Person
    let dinner: Hangout
    let bill: Expense
    private let service = FakeBills()

    /// 66.00 for 60.00 of items, so everything is 10% more: steak 26.40, pizza 19.80, 2 × latte 4.95, water 9.90.
    init() async throws {
        container = try AppEnvironment.makeModelContainer(inMemory: true)
        people = PeopleService(context: container.mainContext)
        hangouts = HangoutService(context: container.mainContext, settings: settings)
        me = try people.ensureMe()
        try people.rename(me, to: "Alex")
        ana = try people.add(name: "Ana", email: "ana@example.com")
        rafi = try people.add(name: "Rafi")
        dinner = try hangouts.create(title: "Friday", date: .now, people: [me, ana, rafi], currencyCode: "USD")
        bill = try hangouts.save(ExpenseDraft(
            id: UUID(), title: "Green Garden", total: Money(minor: 6600), payerID: me.id, participantIDs: Set(dinner.memberIDs),
            items: [ItemDraft(title: "Steak", amount: Money(minor: 2400)), ItemDraft(title: "Pizza", amount: Money(minor: 1800)),
                    ItemDraft(title: "Latte", amount: Money(minor: 450)), ItemDraft(title: "Latte", amount: Money(minor: 450)),
                    ItemDraft(title: "Water", amount: Money(minor: 900))],
            itemsDecide: true), in: dinner)
        let service = service
        mail = MailService(context: container.mainContext, hangouts: hangouts, settings: settings, store: .inMemory(),
                           defaults: defaults) { try await service.reply(to: $0) }
        try await mail.connect(code: "https://mail.example.com#0123456789abcdef0123456789abcdef")
    }

    private func model() throws -> PicksModel { PicksModel(try #require(mail.picks(in: dinner).first), hangouts: hangouts, mail: mail) }
    private func share(_ person: Person) throws -> Int64 { try hangouts.calculate(dinner).get().responsibility[MemberID(person.id)]?.minor ?? 0 }
    private func shares() throws -> [Int64] { try [me, ana, rafi].map(share) }
    private func row(_ title: String, in model: PicksModel) throws -> PicksModel.Row { try #require(model.rows.first { $0.title == title }) }

    @Test func sharedItemsSplitBetweenWhoeverTickedThem() async throws {
        _ = try await mail.pickLink(for: bill)
        await service.answer(as: ana.id, ["Steak", "Pizza"])
        await service.answer(as: rafi.id, ["Pizza"])
        await mail.refresh()
        #expect(try shares() == [2200, 2200, 2200], "nothing moves before you use the answers")

        let model = try model()
        #expect(model.ask.isComplete)
        #expect(try row("Pizza", in: model).members == [ana.id, rafi.id])
        #expect(try row("Water", in: model).members.isEmpty)
        #expect(model.share(of: ana).minor == 2640 + 990 + 660)
        #expect(try shares() == [2200, 2200, 2200], "looking changes nothing either")

        try model.use()
        // Lattes and water, 19.80, are shared by all three.
        #expect(try shares() == [660, 4290, 1650])
        #expect(try shares().reduce(0, +) == 6600)
        #expect(bill.totalMinor == 6600 && bill.payerID == me.id)
    }

    @Test func anAnswerOnlyChangesThatPersonsPart() async throws {
        let editor = ExpenseEditorModel(hangout: dinner, expense: bill, service: hangouts)
        editor.items[0].members = [ana.id, rafi.id]
        editor.items[1].members = [rafi.id]
        try editor.save()
        _ = try await mail.pickLink(for: bill)
        await service.answer(as: ana.id, ["Pizza"])
        await mail.refresh()
        let model = try model()
        #expect(try row("Steak", in: model).members == [rafi.id], "Ana says it wasn't theirs; Rafi hasn't said anything")
        #expect(try row("Pizza", in: model).members == [ana.id, rafi.id])
        #expect(model.missing.map(\.name) == ["Alex", "Rafi"])
    }

    @Test func yourWordWinsButOnlyAboutWhoYouChanged() async throws {
        _ = try await mail.pickLink(for: bill)
        await service.answer(as: ana.id, ["Steak"])
        await mail.refresh()
        let model = try model()
        model.toggleMine(try row("Pizza", in: model))
        model.setMembers([], of: try row("Steak", in: model).id)
        #expect(try row("Steak", in: model).members.isEmpty)

        // More answers arrive while it's open.
        await service.answer(as: rafi.id, ["Pizza", "Steak"])
        await service.answer(as: ana.id, ["Steak", "Water"])
        await mail.refresh()
        model.update()
        #expect(try row("Pizza", in: model).members == [me.id, rafi.id])
        #expect(try row("Steak", in: model).members == [rafi.id], "you took Ana off it")
        #expect(try row("Water", in: model).members == [ana.id])
        #expect(model.missing.isEmpty)

        // Closing the page and coming back later keeps what you said.
        #expect(try self.model().rows == model.rows)
        model.toggleMine(try row("Pizza", in: model))
        #expect(try row("Pizza", in: model).members == [rafi.id])
    }

    @Test func usingItTwiceChangesNothing() async throws {
        _ = try await mail.pickLink(for: bill)
        await service.answer(as: ana.id, ["Steak"])
        await mail.refresh()
        let model = try model()
        try model.use()
        let after = try shares(), items = bill.itemDrafts
        try model.use()
        #expect(try shares() == after && bill.itemDrafts == items)
        #expect(mail.asks.isEmpty)
        await mail.refresh()
        #expect(await service.ids().isEmpty, "gone online too")
        #expect(await service.calls == ["PUT", "close"])
        await mail.refresh()
        #expect(mail.finished.isEmpty && mail.asks.isEmpty)
    }

    @Test func usingItWithoutASignalClosesThePageLater() async throws {
        _ = try await mail.pickLink(for: bill)
        await service.answer(as: ana.id, ["Steak"])
        await mail.refresh()
        await service.set(status: 0)
        try model().use()
        await mail.refresh()
        #expect(mail.problem == .offline && mail.asks.isEmpty)
        await service.set(status: 200)
        await mail.refresh()
        #expect(mail.asks.isEmpty, "it doesn't come back")
        #expect(await service.ids().isEmpty)
    }

    @Test func stoppingLeavesTheBillAlone() async throws {
        _ = try await mail.pickLink(for: bill)
        await service.answer(as: ana.id, ["Steak"])
        await mail.refresh()
        try model().stop()
        await mail.refresh()
        #expect(try shares() == [2200, 2200, 2200])
        #expect(await service.ids().isEmpty)
        // Asking again later starts fresh, and isn't mistaken for the one that's done.
        _ = try await mail.pickLink(for: bill)
        #expect(mail.ask(about: bill)?.answered == 0)
        await mail.refresh()
        #expect(mail.ask(about: bill) != nil)
    }

    @Test func fixingAnItemKeepsTheOtherAnswers() async throws {
        let first = try await mail.pickLink(for: bill)
        await service.answer(as: ana.id, ["Steak", "Pizza"])
        await mail.refresh()
        let editor = ExpenseEditorModel(hangout: dinner, expense: bill, service: hangouts)
        editor.items[0].amountText = "26.00"
        editor.items.append(.init(title: "Cake", amountText: "5"))
        try editor.save()

        let before = try model()
        #expect(try row("Pizza", in: before).members == [ana.id])
        #expect(try !row("Steak", in: before).isOnPage && !row("Cake", in: before).isOnPage)
        #expect(try row("Steak", in: before).members.isEmpty)

        #expect(try await mail.pickLink(for: bill).url == first.url, "the same link")
        let after = try model()
        #expect(after.rows.filter { !$0.isOnPage }.isEmpty)
        #expect(try row("Pizza", in: after).members == [ana.id])
        #expect(after.ask.answered == 1)
    }

    @Test func twoOfTheSameAreTwoItems() async throws {
        let ids = BillPicks.ids(of: bill.itemDrafts)
        #expect(Set(ids).count == 5)
        #expect(ids == BillPicks.ids(of: bill.itemDrafts), "the same every time")
        #expect(ids.filter { $0.wholeMatch(of: /[0-9a-f]{16}/) == nil }.isEmpty)
    }

    @Test func onlyWhatThePageNeedsGoesOnline() async throws {
        let link = try await mail.pickLink(for: bill)
        #expect(link.url.absoluteString == "https://mail.example.com/b/\(bill.id.uuidString)/sig")
        #expect(link.message == "What did you have at Green Garden? Tap your name and tick it here:")
        let body = try #require(await service.bodies.first)
        for expected in ["Green Garden", "Ana", "Rafi", "Alex", "Steak", dinner.formatter.string(Money(minor: 2400))] { #expect(body.contains(expected), "\(expected)") }
        for secret in ["ana@example.com", dinner.formatter.string(Money(minor: 6600)), "Friday", dinner.id.uuidString] { #expect(!body.contains(secret), "\(secret)") }
    }

    @Test func someoneNotOnTheBillIsntAsked() async throws {
        let taxi = try hangouts.save(ExpenseDraft(id: UUID(), title: "Snacks", total: Money(minor: 1000), payerID: me.id, participantIDs: [me.id, ana.id],
                                                  items: [ItemDraft(title: "Chips", amount: Money(minor: 1000))], itemsDecide: true), in: dinner)
        _ = try await mail.pickLink(for: taxi)
        #expect(mail.ask(about: taxi)?.people == [ana.id])
        #expect(try #require(await service.bodies.first).contains("Rafi") == false)
    }

    @Test func onlyBillsWithItemsOfTheirOwnCanBeAskedAbout() async throws {
        #expect(mail.canAsk(about: bill))
        let cab = try hangouts.save(ExpenseDraft(id: UUID(), title: "Cab", total: Money(minor: 1000), payerID: me.id,
                                                 participantIDs: Set(dinner.memberIDs)), in: dinner)
        #expect(!mail.canAsk(about: cab), "no items")
        let mine = try hangouts.save(ExpenseDraft(id: UUID(), title: "Book", total: Money(minor: 1000), payerID: me.id, participantIDs: [me.id],
                                                  items: [ItemDraft(title: "Book", amount: Money(minor: 1000))], itemsDecide: true), in: dinner)
        #expect(!mail.canAsk(about: mine), "nobody to ask")
        bill.itemsDecide = false
        #expect(!mail.canAsk(about: bill), "an old scan")
        bill.itemsDecide = true
        try mail.disconnect()
        #expect(!mail.canAsk(about: bill))
    }

    @Test func aDeletedBillsPageCloses() async throws {
        _ = try await mail.pickLink(for: bill)
        try hangouts.delete(bill)
        await mail.refresh()
        #expect(mail.asks.isEmpty)
        #expect(await service.ids().isEmpty)
    }

    @Test func newsComesOncePerAnswer() async throws {
        var news: [PickNews] = []
        mail.onPicks = { news += $0.map(\.news) }
        _ = try await mail.pickLink(for: bill)
        #expect(mail.isWaiting && mail.newCount == 0)
        await service.answer(as: ana.id, ["Steak"])
        await mail.refresh()
        await mail.refresh()
        #expect(news == [PickNews(billID: bill.id, title: "Ana picked what they had", body: "Green Garden · 1 of 2 so far")])
        #expect(mail.newCount == 1)
        mail.markLooked(bill.id)
        #expect(mail.newCount == 0)

        await service.answer(as: rafi.id, [])
        await mail.refresh()
        #expect(news.last == PickNews(billID: bill.id, title: "Everyone has picked", body: "Green Garden · Tap to check it"))
        #expect(mail.newCount == 1)

        // What you're looking at isn't news.
        mail.lookingAt = bill.id
        await service.answer(as: ana.id, ["Pizza"])
        await mail.refresh()
        #expect(news.count == 2 && mail.newCount == 0)
    }

    @Test func itsKeptBetweenLaunches() async throws {
        _ = try await mail.pickLink(for: bill)
        await service.answer(as: ana.id, ["Steak"])
        await mail.refresh()
        mail.markLooked(bill.id)
        let store = MailConnectionStore.inMemory(mail.connection)
        let again = MailService(context: container.mainContext, hangouts: hangouts, settings: settings, store: store, defaults: defaults)
        #expect(again.asks == mail.asks && again.newCount == 0)
    }

    @Test func anOlderServiceSaysItNeedsAnUpdate() async throws {
        await service.forgetHowBillsWork()
        await mail.refresh()
        #expect(mail.problem == nil, "nothing's wrong until you ask")
        await #expect(throws: MailError.outdated) { try await mail.pickLink(for: bill) }
        #expect(mail.asks.isEmpty)
    }

    @Test func deletingEverythingOnlineForgetsIt() async throws {
        _ = try await mail.pickLink(for: bill)
        try await mail.deleteEverythingOnline()
        #expect(mail.asks.isEmpty)
        #expect(await service.ids().isEmpty)
        #expect(try shares() == [2200, 2200, 2200])
    }

    @Test func anotherCurrencyShowsThePrintedPrices() async throws {
        let lunch = try hangouts.save(ExpenseDraft(
            id: UUID(), title: "Lunch", total: Money(minor: 6104), bill: ForeignBill(currencyCode: "CHF", total: Money(minor: 5450)), payerID: me.id,
            participantIDs: Set(dinner.memberIDs), items: [ItemDraft(title: "Schnitzel", amount: Money(minor: 2200)), ItemDraft(title: "Spätzli", amount: Money(minor: 3250))],
            itemsDecide: true), in: dinner)
        _ = try await mail.pickLink(for: lunch)
        #expect(try #require(await service.bodies.first).contains("CHF"))
        await service.answer(as: ana.id, ["Schnitzel"])
        await service.answer(as: rafi.id, ["Spätzli"])
        await mail.refresh()
        let model = PicksModel(try #require(mail.picks().first { $0.expense.id == lunch.id }), hangouts: hangouts, mail: mail)
        #expect(model.share(of: ana).minor == 2464 && model.share(of: rafi).minor == 3640)
        try model.use()
        #expect(lunch.totalMinor == 6104 && lunch.bill?.total.minor == 5450)
        #expect(lunch.orderedItems.map(\.amountMinor) == [2200, 3250])
    }
}
