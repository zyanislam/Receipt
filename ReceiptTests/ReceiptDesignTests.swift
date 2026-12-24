import Foundation
import SplitKit
import SwiftData
import Testing
@testable import Receipt

@MainActor
@Suite("Receipt designs")
struct ReceiptDesignTests {
    let container: ModelContainer
    let hangouts: HangoutService
    let me: Person, ana: Person, rafi: Person

    init() throws {
        container = try AppEnvironment.makeModelContainer(inMemory: true)
        let people = PeopleService(context: container.mainContext)
        hangouts = HangoutService(context: container.mainContext)
        me = try people.ensureMe()
        ana = try people.add(name: "Anastasia")
        rafi = try people.add(name: "Rafiqul")
    }

    private func card(_ title: String = "Älps weekend", bills: Int = 3) throws -> ShareCard {
        let date = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 12))!
        let trip = try hangouts.create(title: title, date: date, people: [me, ana, rafi], currencyCode: "USD")
        for index in 0..<bills {
            try hangouts.save(ExpenseDraft(id: UUID(), title: "Bill \(index)", total: Money(minor: 1_234), payerID: ana.id, coPayers: [rafi.id: Money(minor: 100)],
                                           participantIDs: Set(trip.memberIDs)), in: trip)
        }
        return ShareCard(hangout: trip, calculation: hangouts.calculate(trip), instructions: "IBAN 12345", locale: Locale(identifier: "en_US"))
    }

    /// Everything a design could print.
    private func text(_ card: ShareCard) -> String {
        ([card.title, card.subtitle, card.total, card.date, card.code, card.number, card.instructions ?? "", card.problem ?? ""]
            + (card.items + card.shares + card.transfers).flatMap { [$0.label, $0.note ?? "", $0.amount] }).joined(separator: "|")
    }

    @Test func aStoryNeverSaysWhoCameOrWhoOwes() throws {
        let card = try card()
        #expect(text(card).contains("Anastasia") && text(card).contains("IBAN") && !card.transfers.isEmpty)
        for showsAmounts in [true, false] {
            let story = card.story(showsAmounts: showsAmounts)
            for secret in ["Anastasia", "Rafiqul", "Me", "IBAN"] { #expect(!text(story).contains(secret)) }
            #expect(story.isStory && story.shares.isEmpty && story.transfers.isEmpty && !story.isSettled, "nor that anyone has paid")
        }
    }

    @Test func hiddenAmountsAreGoneEverywhere() throws {
        let card = try card()
        #expect(card.total == "$37.02" && card.number == "0412263702")
        let story = card.story(showsAmounts: false)
        #expect(story.items.map(\.amount) == ["✓", "✓", "✓"] && story.total == "Priceless")
        #expect(!text(story).contains("12.34") && !text(story).contains("37.02") && !text(story).contains("3702"), "not in the barcode either")
        #expect(card.story(showsAmounts: true).total == "$37.02")
    }

    @Test(arguments: [(5, 5, nil), (6, 6, nil), (7, 6, "and 2 more"), (12, 6, "and 7 more")] as [(Int, Int, String?)])
    func aStoryKeepsToWhatFits(bills: Int, lines: Int, last: String?) throws {
        let story = try card(bills: bills).story(showsAmounts: true)
        #expect(story.items.count == lines)
        if let last { #expect(story.items.last?.label == last && story.items.last?.amount == "") }
    }

    @Test func theDetailsComeFromTheHangout() throws {
        let trip = try card()
        #expect(trip.kind == .trip && trip.code == "ALP" && trip.peopleCount == 3)
        // Nothing to make a code of.
        #expect(try card("2026!").code.isEmpty)
        #expect(try card("বন্ধু").code.count <= 3)
    }

    @Test func eachHangoutRemembersItsDesign() {
        let defaults = UserDefaults(suiteName: "designs.\(UUID().uuidString)")!
        let settings = AppSettings(defaults: defaults), dinner = UUID(), trip = UUID()
        #expect(settings.design(for: dinner) == .classic)
        settings.setDesign(.arcade, for: dinner)
        settings.setDesign(.boarding, for: trip)
        let reopened = AppSettings(defaults: defaults)
        #expect(reopened.design(for: dinner) == .arcade && reopened.design(for: trip) == .boarding)
        #expect(reopened.design(for: UUID()) == .boarding, "a new one starts with the last you picked")
        // Made by a newer version.
        defaults.set([dinner.uuidString: "hologram"], forKey: "settings.hangoutDesigns")
        #expect(AppSettings(defaults: defaults).design(for: dinner) == .boarding)
    }

    @Test func everyDesignHasItsOwnNameAndWords() {
        #expect(Set(ReceiptDesign.allCases.map(\.name)).count == 10)
        for design in ReceiptDesign.allCases {
            let words = design.words
            #expect(![words.items, words.total, words.shares, words.toPay, words.settled, words.goodbye].contains(""))
        }
    }
}
