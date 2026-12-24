import Foundation
import SplitKit
import SwiftData
import Testing
@testable import Receipt

/// One receipt from several photos, and honest about what it isn't sure of.
@MainActor
@Suite("Smart scan")
struct SmartScanTests {
    let container: ModelContainer
    let receipts: ReceiptService
    let me: Person, ana: Person
    let night: Hangout

    init() throws {
        container = try AppEnvironment.makeModelContainer(inMemory: true)
        let people = PeopleService(context: container.mainContext)
        let hangouts = HangoutService(context: container.mainContext)
        receipts = ReceiptService(context: container.mainContext, hangouts: hangouts)
        me = try people.ensureMe()
        ana = try people.add(name: "Ana")
        night = try hangouts.create(title: "Night", date: .now, people: [me, ana], currencyCode: "USD")
    }

    /// Lines split by ";". A "?" in front means it read badly.
    private func model(_ helper: ReceiptHelper? = nil) -> ScanModel {
        ScanModel(hangout: night, service: receipts, helper: helper ?? self.helper()) { data, _ in
            guard let text = String(data: data, encoding: .utf8), !text.isEmpty else { throw ServiceError.notAPhoto }
            return .init(photo: data, rows: text.components(separatedBy: ";").map {
                ReceiptRow(text: $0.hasPrefix("?") ? String($0.dropFirst()) : $0, confidence: $0.hasPrefix("?") ? 0.3 : 1, strip: Data("strip".utf8))
            })
        }
    }

    private func photo(_ text: String) -> Data { Data(text.utf8) }
    private func items(_ receipt: ScanModel.Receipt) -> [String] { receipt.items.map { "\($0.title) \($0.amountText)" } }

    private let whole = "Big Shop;Bread 3.00;Milk 2.00;Eggs 4.00;Butter 5.00;Subtotal 14.00;Total 14.00"

    // MARK: Several photos

    @Test(arguments: [
        ["Big Shop;Bread 3.00;Milk 2.00", "Eggs 4.00;Butter 5.00;Subtotal 14.00;Total 14.00"],
        ["Eggs 4.00;Butter 5.00;Subtotal 14.00;Total 14.00", "Big Shop;Bread 3.00;Milk 2.00"],
        ["Big Shop;Bread 3.00;Milk 2.00;Eggs 4.00", "Milk 2.00;Eggs 4.00;Butter 5.00;Subtotal 14.00;Total 14.00"],
        ["Big Shop;Bread 3.00;Milk 2.00;Eggs 4.00;Butter 5.00;Subtotal 14.00;Total 14.00", "Big Shop;Bread 3.00;Milk 2.00;Eggs 4.00;Butter 5.00;Subtotal 14.00;Total 14.00"],
        ["Big Shop;Bread 3.00;Eggs 4.00;Subtotal 14.00;Total 14.00", "Big Shop;Milk 2.00;Eggs 4.00;Butter 5.00;Subtotal 14.00;Total 14.00"],
        ["Big Shop;Bread 3.00;Milk 2.00", "Milk 2.00;Eggs 4.00", "Eggs 4.00;Butter 5.00;Subtotal 14.00;Total 14.00"],
    ]) func everyPhotoMakesOneReceipt(photos: [String]) async throws {
        let model = model()
        try await model.add(photos.map(photo))
        #expect(model.receipts.count == 1)
        let receipt = model.receipts[0]
        #expect(items(receipt) == ["Bread 3", "Milk 2", "Eggs 4", "Butter 5"])
        #expect(receipt.totalText == "14" && receipt.pages.count == photos.count)
        #expect(model.isConfident(about: receipt) && receipt.separate.isEmpty)
        #expect(!model.isWorking)
    }

    /// Two poor photos of the same receipt, each wrong somewhere else.
    @Test func photosCorrectEachOther() async throws {
        let model = model()
        try await model.add([photo("Big Shop;?Bread 8.00;Milk 2.00;Eggs 4.00;Butter 5.00;Subtotal 14.00;Total 14.00"),
                             photo("Big Shop;Bread 3.00;?Mi1k 2.00;Eggs 4.00;?8utter 5.00;Subtotal 14.00;Total 14.00")])
        #expect(items(model.receipts[0]) == ["Bread 3", "Milk 2", "Eggs 4", "Butter 5"])
        #expect(model.isConfident(about: model.receipts[0]))
    }

    /// From an iPhone: the seam of two halves, with smudges on the prices.
    @Test func aSmudgedSeamCountsOnce() async throws {
        let model = model()
        try await model.add([photo("Star Kabab;Naan 1 208.00 208.00;Firni 2 467.00 934.00ł"), photo("Firni 2 934.0ł;Jorda 504.00 504.0ął;Total 1646.00")])
        #expect(items(model.receipts[0]) == ["Naan 208", "Firni 934", "Jorda 504"])
        // Too different to match line by line, but exactly what's too much.
        let other = self.model()
        try await other.add([photo("Star Kabab;Naan 208.00;Garlic Firni sweet 934.00"), photo("Garl1c F1rn1 swee 934.00;Jorda 504.00;Total 1646.00")])
        #expect(other.receipts[0].items.count == 3 && other.gap(in: other.receipts[0]) == nil)
    }

    @Test func aPriceWithoutANameIsAskedAbout() async throws {
        let model = model()
        try await model.add([photo("Star Kabab;Naan 208.00;1 308.00;Total 516.00")])
        #expect(items(model.receipts[0]) == ["Naan 208", "Item 308"])
        #expect(model.receipts[0].items[1].doubt == .name(suggestion: nil))
        #expect(!model.isConfident(about: model.receipts[0]))
    }

    @Test func theSameItemTwiceStaysTwice() async throws {
        let model = model()
        try await model.add([photo("Bar;Beer 5.00;Beer 5.00;Total 10.00"), photo("Bar;Beer 5.00;Beer 5.00;Total 10.00")])
        #expect(items(model.receipts[0]) == ["Beer 5", "Beer 5"])
    }

    @Test func differentReceiptsAreAskedAbout() async throws {
        let model = model()
        try await model.add([photo(whole), photo("Bar Nine;Beer 6.00;Nuts 2.00;Total 8.00"), photo("Bar Nine;Beer 6.00;Nuts 2.00;Total 8.00")])
        #expect(model.receipts.count == 1, "never several on its own")
        #expect(model.receipts[0].separate == [[0], [1, 2]])
        #expect(!model.canSave && !model.isConfident(about: model.receipts[0]), "one of them would be lost")
        await model.separate(model.receipts[0].id)
        #expect(model.receipts.map(\.title) == ["Big Shop", "Bar Nine"])
        #expect(model.receipts.map(\.totalText) == ["14", "8"])
        #expect(model.receipts[1].pages.count == 2)

        try await model.add([photo(whole), photo("Bar Nine;Beer 6.00;Nuts 2.00;Total 8.00")])
        await model.keepTogether(model.receipts[2].id)
        #expect(model.receipts[2].separate.isEmpty && model.canSave)
        #expect(!model.isConfident(about: model.receipts[2]), "two printed totals: it can't be sure")
    }

    @Test func anotherPhotoKeepsWhatYouSaid() async throws {
        let model = model()
        try await model.add([photo("Big Shop;Bread 3.00;Milk 2.00;Total 9.00")])
        #expect(model.gap(in: model.receipts[0]) == Money(minor: 400))
        model.receipts[0].items[0].members = [ana.id]
        model.receipts[0].items[1].title = "Oat milk"
        model.receipts[0].payerID = ana.id
        try await model.add([photo("Big Shop;Bread 3.00;Milk 2.00;Eggs 4.00;Total 9.00")], to: model.receipts[0].id)
        #expect(model.receipts.count == 1)
        #expect(items(model.receipts[0]) == ["Bread 3", "Milk 2", "Eggs 4"])
        #expect(model.receipts[0].items[0].members == [ana.id] && model.receipts[0].payerID == ana.id)
        #expect(model.isConfident(about: model.receipts[0]))
    }

    // MARK: Being honest

    @Test func itAsksAboutWhatItIsNotSureOf() async throws {
        let model = model()
        try await model.add([photo("Berghotel;Latte 9.00;Glok1 5.00;?Schnitzel 22.00;Total 40.00")])
        let receipt = model.receipts[0]
        #expect(receipt.items.map(\.doubt) == [nil, .name(suggestion: nil), .price])
        #expect(model.questions(for: receipt) == [.item(receipt.items[1].id), .item(receipt.items[2].id), .gap(Money(minor: 400))])
        #expect(!model.isConfident(about: receipt) && model.warning(for: receipt) == "3 things to check")
        #expect(receipt.items[1].strip != nil, "with the line from the photo")

        model.receipts[0].items[1] = .init(id: receipt.items[1].id, title: "Gloki", amountText: "5")
        model.receipts[0].items[2].amountText = "26"
        model.receipts[0].items[2].doubt = nil
        #expect(model.isConfident(about: model.receipts[0]))

        // Or it's fine as it is: nobody has to answer anything.
        let lazy = self.model()
        try await lazy.add([photo("Berghotel;Glok1 5.00;Total 9.00")])
        #expect(lazy.canSave)
        lazy.receipts[0].acceptsGap = true
        #expect(lazy.questions(for: lazy.receipts[0]).count == 1)
    }

    @Test func nothingToCompareWithIsNotConfidence() async throws {
        let model = model()
        try await model.add([photo("Stall;Tea 2.00;Cake 3.00")])
        #expect(model.receipts[0].totalText == "5")
        #expect(model.questions(for: model.receipts[0]).isEmpty && model.warning(for: model.receipts[0]) == nil)
        #expect(!model.isConfident(about: model.receipts[0]))
    }

    // MARK: The model's help

    private func helper(spelling: [String: (String, Bool)] = [:], reading: ReceiptHelper.Reading? = nil) -> ReceiptHelper {
        ReceiptHelper { names in names.map { spelling[$0] ?? ($0, true) } } read: { _ in reading }
    }

    @Test func spellingIsFixedButNamesAreNotReplaced() async throws {
        let model = model(helper(spelling: [
            "Schweinschnitzei": ("Schweinschnitzel", true), "Latte": ("Cappuccino", true), "Ch8ospàt211": ("Chops", true),
            "Glok1": ("Glok", false), "Chäespätzl1": ("Chäespätzli", true), "Berqhotel": ("Berghotel", true),
        ]))
        try await model.add([photo("Berqhotel;Schweinschnitzei à 22.00 C 22.00;Latte 9.00;Ch8ospàt211 18.50;Glok1 5.00;Chäespätzl1 1.00;Total 55.50")])
        let receipt = model.receipts[0]
        #expect(receipt.items.map(\.title) == ["Schweinschnitzel", "Latte", "Ch8ospàt211", "Glok1", "Chäespätzli"])
        #expect(receipt.items.map(\.doubt) == [nil, .name(suggestion: nil), .name(suggestion: "Chops"), .name(suggestion: nil), nil])
        #expect(receipt.title == "Berghotel")
        #expect(receipt.text.contains("Schweinschnitzei à 22.00 C 22.00"), "what was printed is kept as it was read")
    }

    /// From an iPhone: names that look like words, so only the model noticed.
    @Test func aNameTheModelDoesNotKnowIsAskedAbout() async throws {
        let model = model(helper(spelling: [
            "liramisu": ("Liramisu", false), "Mushicen risctto": ("Mushicen risctto", false), "Muchreem risette": ("Mushroom risotto", true),
            "Coca Cola 250ml": ("Coca Cola", true), "Gred Garcen": ("Gred Garcen", false),
        ]))
        try await model.add([photo("Gred Garcen;liramisu 6.00;Mushicen risctto 9.00;Muchreem risette 8.00;Coca Cola 250ml 2.00;Total 25.00")])
        let receipt = model.receipts[0]
        #expect(receipt.items.map(\.title) == ["liramisu", "Mushicen risctto", "Muchreem risette", "Coca Cola 250ml"], "nothing is changed on a guess")
        #expect(receipt.items.map(\.doubt) == [.name(suggestion: nil), .name(suggestion: nil), .name(suggestion: "Mushroom risotto"), nil])
        #expect(model.questions(for: receipt).count == 4 && model.questions(for: receipt).last == .shop)
        #expect(!model.isConfident(about: receipt))
        for index in 0..<3 { model.receipts[0].items[index].doubt = nil }
        #expect(!model.isConfident(about: model.receipts[0]) && model.warning(for: model.receipts[0]) == "1 thing to check")
        model.receipts[0].title = "Green Garden"
        model.receipts[0].titleDoubt = nil
        #expect(model.isConfident(about: model.receipts[0]))
        // Another photo doesn't undo any of it.
        try await model.add([photo("Green Garcen;liramisu 6.00;Mushicen risctto 9.00;Muchreem risette 8.00;Coca Cola 250ml 2.00;Total 25.00")], to: receipt.id)
        #expect(model.receipts[0].title == "Green Garden" && model.isConfident(about: model.receipts[0]))
    }

    @Test(arguments: [
        ("Schweinschnitzei", "Schweinschnitzel", "Schweinschnitzel", nil),
        ("Gruyère", "Gruyere", "Gruyère", nil), ("Tacos al pastor", "Tacos al Pastor", "Tacos al pastor", nil),
        ("Carciofi alla giudia", "Carroccoli alla giudia", "Carciofi alla giudia", ReceiptDoubt.name(suggestion: "Carroccoli alla giudia")),
        ("Gred salmor", "Red Salmon", "Gred salmor", ReceiptDoubt.name(suggestion: "Red Salmon")),
        ("Glok1", "Gloki", "Gloki", nil), ("Item", "Item", "Item", ReceiptDoubt.name(suggestion: nil)),
    ]) func onlyOneWrongLetterIsFixedUnasked(read: String, guess: String, name: String, doubt: ReceiptDoubt?) {
        let result = ReceiptChecker.name(read, guess: (guess, true))
        #expect(result.name == name && result.doubt == doubt)
    }

    /// On an iPhone without the model, or when it takes too long.
    @Test func withoutTheModelItDoesNotClaimToBeSure() async throws {
        let model = model(ReceiptHelper.none)
        try await model.add([photo(whole)])
        #expect(items(model.receipts[0]) == ["Bread 3", "Milk 2", "Eggs 4", "Butter 5"])
        #expect(model.questions(for: model.receipts[0]).isEmpty && !model.isConfident(about: model.receipts[0]))
    }

    /// The parser took the wrong column; the model didn't, and the receipt agrees with it.
    @Test func theModelHelpsWhenItAddsUp() async throws {
        let rows = "Cafe;Latte 9.00 A 4.50;Cake 5.00;Total 14.00"
        let right = ReceiptHelper.Reading(items: [.init(name: "Latte", amount: "9.00"), .init(name: "Cake", amount: "5.00")], total: "14.00")
        let model = model(helper(reading: right))
        try await model.add([photo(rows)])
        #expect(items(model.receipts[0]) == ["Latte 9", "Cake 5"] && model.isConfident(about: model.receipts[0]))
    }

    /// What it really said about a poor photo on an iPhone.
    @Test(arguments: [
        ReceiptHelper.Reading(items: [.init(name: "Chicken Parmesan", amount: "14.00"), .init(name: "Garlic Bread", amount: "3.00")], total: "17.00"),
        ReceiptHelper.Reading(items: [.init(name: "Latte", amount: "7.00"), .init(name: "Cake", amount: "7.00")], total: "14.00"),
        ReceiptHelper.Reading(items: [.init(name: "Latte", amount: "14.00")], total: "nonsense"),
        ReceiptHelper.Reading(items: [], total: "14.00"),
    ]) func whatTheModelMakesUpIsNotBelieved(reading: ReceiptHelper.Reading) async throws {
        let model = model(helper(reading: reading))
        try await model.add([photo("Cafe;Latte 9.00;Total 16.00")])
        #expect(items(model.receipts[0]) == ["Latte 9"] && model.receipts[0].totalText == "16")
        #expect(!model.isConfident(about: model.receipts[0]))
    }

    @Test func likenessAndOddNames() {
        #expect(ReceiptChecker.likeness("Schnitzel", "schnitzel") == 1 && ReceiptChecker.likeness("", "") == 1)
        #expect(ReceiptChecker.likeness("Glok1", "Gloki") == 0.8 && ReceiptChecker.likeness("Latte", "Pizza") < 0.3)
        for odd in ["ßickt", "Glok1", "Ch8ospàt211", "฿ickt", "IxSchnitzel", "7", ""] { #expect(ReceiptChecker.looksMisread(odd), "\(odd)") }
        for fine in ["Coca Cola 250ml", "7 Up", "McFlurry", "Crème brûlée", "Fish & Chips (large)", "Ben's 50% Special", "কাচ্চি", "Pizza No. 4"] {
            #expect(!ReceiptChecker.looksMisread(fine), "\(fine)")
        }
    }
}
