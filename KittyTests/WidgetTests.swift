import Foundation
import SplitKit
import SwiftData
import Testing
@testable import Kitty

@MainActor
@Suite("Widget")
struct WidgetTests {
    let container: ModelContainer
    let people: PeopleService
    let hangouts: HangoutService
    let lock: AppLock
    let widget: WidgetService
    let folder = FileManager.default.temporaryDirectory.appending(path: "widget-\(UUID().uuidString)")
    let me: Person, ana: Person, rafi: Person

    init() throws {
        container = try AppEnvironment.makeModelContainer(inMemory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let context = container.mainContext
        people = PeopleService(context: context)
        hangouts = HangoutService(context: context)
        lock = AppLock(defaults: UserDefaults(suiteName: "kitty.widget.\(UUID().uuidString)")!) { _ in .yes }
        widget = WidgetService(context: context, ledger: LedgerService(context: context, hangouts: hangouts), lock: lock, folder: folder)
        me = try people.ensureMe()
        ana = try people.add(name: "Ana")
        rafi = try people.add(name: "Rafi")
    }

    private var shown: WidgetBalance? { WidgetBalance.read(from: folder) }
    private var file: String {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .compactMap { try? String(contentsOf: $0, encoding: .utf8) }.joined()
    }

    @discardableResult
    private func hangout(_ title: String, total: Int64, payer: Person, with friend: Person, currency: String = "USD") throws -> Hangout {
        let hangout = try hangouts.create(title: title, date: .now, people: [me, friend], currencyCode: currency)
        try hangouts.save(ExpenseDraft(id: UUID(), title: title, total: Money(minor: total * 100), payerID: payer.id,
                                       participantIDs: Set(hangout.memberIDs)), in: hangout)
        return hangout
    }

    private func text(_ major: Int64, _ currency: String = "USD") -> String {
        MoneyFormatter(currencyCode: currency).string(Money(minor: major * 100))
    }

    @Test func itFollowsYourBalance() throws {
        widget.update()
        #expect(shown == WidgetBalance(state: .empty))
        let dinner = try hangout("Dinner", total: 100, payer: me, with: ana)
        try hangout("Cab", total: 40, payer: rafi, with: rafi)
        try hangout("Tea", total: 60, payer: me, with: ana, currency: "BDT")
        widget.update()
        #expect(shown == WidgetBalance(state: .open, owedToYou: [text(30, "BDT"), text(50)], youOwe: [text(20)]))

        for hangout in try container.mainContext.fetch(FetchDescriptor<Hangout>()) {
            for transfer in try hangouts.calculate(hangout).get().transfers { try hangouts.checkOff(transfer, in: hangout) }
        }
        widget.update()
        #expect(shown == WidgetBalance(state: .square))
        #expect(dinner.payments?.count == 1)
    }

    /// Only means something on an iPhone, where the app has a folder it shares with the widget.
    @Test func theStoreStaysInTheAppsOwnFolder() {
        let store = AppEnvironment.configuration(Schema(versionedSchema: KittySchemaV5.self)).url
        #expect(!store.path.contains("AppGroup"))
        #expect(store.deletingLastPathComponent().lastPathComponent == "Application Support")
    }

    @Test func itOnlyGetsTheTotals() throws {
        try hangout("Secret dinner", total: 100, payer: me, with: ana)
        widget.update()
        #expect(file.contains("50"))
        for secret in ["Ana", "Secret", ana.id.uuidString] { #expect(!file.contains(secret)) }
    }

    @Test func theLockTakesTheAmountsAway() async throws {
        try hangout("Dinner", total: 100, payer: me, with: ana)
        widget.update()
        try await lock.set(true)
        widget.update()
        #expect(shown == WidgetBalance(state: .hidden))
        #expect(!file.contains("50"), "not just hidden: gone")
        try await lock.set(false)
        widget.update()
        #expect(shown?.owedToYou == [text(50)])
    }

    @Test func itIsOnlyDrawnAgainWhenSomethingChanged() throws {
        var redraws = 0
        widget.onChange = { redraws += 1 }
        try hangout("Dinner", total: 100, payer: me, with: ana)
        widget.update()
        widget.update()
        #expect(redraws == 1)
        try hangout("Lunch", total: 10, payer: me, with: ana)
        widget.update()
        #expect(redraws == 2)
    }
}
