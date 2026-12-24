import Foundation
import SplitKit
import SwiftData
import Testing
@testable import Receipt

/// A bill in another currency than the hangout's. docs/SPLIT_RULES.md §12.
@MainActor
@Suite("Other currencies")
struct OtherCurrencyTests {
    let container: ModelContainer
    let hangouts: HangoutService
    let receipts: ReceiptService
    let me: Person, ana: Person
    let trip: Hangout

    init() throws {
        container = try AppEnvironment.makeModelContainer(inMemory: true)
        let people = PeopleService(context: container.mainContext)
        hangouts = HangoutService(context: container.mainContext)
        receipts = ReceiptService(context: container.mainContext, hangouts: hangouts)
        me = try people.ensureMe()
        ana = try people.add(name: "Ana")
        trip = try hangouts.create(title: "Alps", date: .now, people: [me, ana], currencyCode: "USD")
    }

    private let home = MoneyFormatter(currencyCode: "USD", locale: Locale(identifier: "en_US"))

    // MARK: What's printed

    @Test(arguments: [
        // The Swiss receipt: francs, and euros for tourists.
        (["Berghotel", "2xLatte Macchiato à 4.50 CHF 9.00", "1xGloki 5.00 CHF 5.00", "Total : CHF 54.50", "Entspricht in Euro 36.33 EUR"], "CHF"),
        (["Total : CHF 54.50", "EUR 36.33", "EUR 36.33"], "CHF"),
        (["1xGloki à 5.00 €HF 5.00", "1xSchnitzel 22.00 CHF 22.00"], "CHF"),
        (["Pizza €12.50", "Total 12,50 €"], "EUR"), (["Kacchi ৳450", "Total ৳900"], "BDT"), (["Ramen JPY 1200", "TOTAL JPY1200"], "JPY"),
        // Words, not currencies.
        (["1 CUP 4.00", "TOP 10.00", "ALL 3.00", "Total 17.00"], nil),
        // Could be several, or nothing to go by.
        (["Burger $12.50", "Total $12.50"], nil), (["Burger 12.50", "Total 12.50"], nil), (["Tea CHF 3.00", "Cake EUR 4.00"], nil),
        (["CHF accepted here", "Total 12.50"], nil),
    ] as [([String], String?)]) func theCurrencyIsReadFromTheReceipt(rows: [String], code: String?) {
        #expect(ReceiptParser.currency(in: rows) == code)
    }

    // MARK: Rate and cost

    @Test func theRateAndTheCostFollowEachOther() {
        var bill = BillCost(home: home)
        bill.setBill(Money(minor: 5_450))
        #expect(!bill.isForeign && bill.cost == Money(minor: 5_450) && bill.foreignBill == nil)

        bill.setCurrency("CHF", rate: nil, bill: Money(minor: 5_450))
        #expect(bill.cost == nil, "never converted by guessing")
        bill.typeRate("1.12")
        #expect(bill.costText == "61.04" && bill.cost == Money(minor: 6_104))
        #expect(bill.foreignBill == ForeignBill(currencyCode: "CHF", total: Money(minor: 5_450)))
        bill.setBill(Money(minor: 10_000))
        #expect(bill.costText == "112", "another bill at the same rate")

        // The bank's amount is a fact, so now the rate follows.
        bill.typeCost("113.5")
        #expect(bill.rateText == "1.135")
        bill.setBill(Money(minor: 5_000))
        #expect(bill.costText == "113.5" && bill.rateText == "2.27")

        for nonsense in ["", "0", "-1", "abc"] {
            bill.typeRate(nonsense)
            #expect(bill.cost == nil && bill.rateText == nonsense)
        }
        bill.setCurrency("USD", rate: nil, bill: Money(minor: 5_000))
        #expect(bill.cost == Money(minor: 5_000) && bill.foreignBill == nil && bill.rateText.isEmpty)
    }

    // MARK: Editor

    private func editor(_ expense: Expense? = nil) -> ExpenseEditorModel { ExpenseEditorModel(hangout: trip, expense: expense, service: hangouts) }

    @Test func aBillInFrancsIsSplitInDollars() throws {
        let model = editor()
        model.title = "Berghotel"
        model.amountText = "54.50"
        #expect(model.canSave && model.amount == Money(minor: 5_450))
        model.setCurrency("CHF")
        #expect(!model.canSave && model.amount == nil && model.saveLabel == "What was it in USD?" && model.problem != nil)
        model.typeRate("1.12")
        #expect(model.canSave && model.amount == Money(minor: 6_104) && model.share(for: ana.id) == Money(minor: 3_052))
        try model.save()

        let saved = try #require(trip.orderedExpenses.first)
        #expect(saved.totalMinor == 6_104 && saved.bill == ForeignBill(currencyCode: "CHF", total: Money(minor: 5_450)))
        #expect(try hangouts.calculate(trip).get().net[MemberID(ana.id)] == Money(minor: -3_052))

        // Opening and saving it again changes nothing.
        let again = editor(saved)
        #expect(again.amountText == "54.5" && again.cost.currencyCode == "CHF" && again.cost.rateText == "1.12" && again.cost.costText == "61.04")
        try again.save()
        #expect(saved.totalMinor == 6_104 && saved.billTotalMinor == 5_450)

        // The next one starts from that rate; a third currency doesn't.
        let next = editor()
        #expect(next.likelyCurrencies == ["USD", "CHF"])
        next.amountText = "10"
        next.setCurrency("CHF")
        #expect(next.amount == Money(minor: 1_120))
        next.setCurrency("EUR")
        #expect(next.amount == nil && next.cost.rateText.isEmpty)

        // It was dollars after all.
        again.setCurrency("USD")
        try again.save()
        #expect(saved.totalMinor == 5_450 && saved.bill == nil)
    }

    @Test func itemsTaxAndOtherPayersWorkInTheirOwnCurrency() throws {
        let model = editor()
        model.setCurrency("CHF")
        model.typeRate("1.12")
        // E17, with items typed in: the total fills itself in, in francs.
        for (title, price, who) in [("Latte", "9", [me, ana]), ("Gloki", "5", [me]), ("Schnitzel", "22", [ana]), ("Spätzli", "18.50", [me, ana])] {
            let id = model.addItem()
            let index = try #require(model.items.firstIndex { $0.id == id })
            model.items[index].title = title
            model.items[index].amountText = price
            model.items[index].members = Set(who.map(\.id))
        }
        #expect(model.amountText == "54.5" && model.amount == Money(minor: 6_104) && model.besidesItems == nil)
        #expect(model.share(for: me.id) == Money(minor: 2_100) && model.share(for: ana.id) == Money(minor: 4_004))
        // Ana put in 20 dollars, not francs.
        model.setPaysTogether(true)
        model.tapPayer(ana)
        model.setCoPayment("20", for: ana.id)
        #expect(model.payerRest == Money(minor: 4_104))
        try model.save()
        let saved = try #require(trip.orderedExpenses.first)
        #expect(saved.itemDrafts.map(\.amount.minor) == [900, 500, 2_200, 1_850], "kept as printed")
        #expect(try hangouts.calculate(trip).get().net[MemberID(ana.id)] == Money(minor: 2_000 - 4_004))

        let taxed = editor()
        taxed.amountText = "100"
        taxed.setCurrency("CHF")
        taxed.setUsesCalculator(true)
        taxed.tipText = "10"
        #expect(taxed.billAmount == Money(minor: 11_000) && taxed.amount == Money(minor: 12_320))
    }

    @Test func currenciesWithoutCents() throws {
        let model = editor()
        model.amountText = "3000"
        model.setCurrency("JPY")
        model.typeRate("0.0067")
        #expect(model.billAmount == Money(minor: 3_000) && model.amount == Money(minor: 2_010))
        try model.save()
        #expect(editor(trip.orderedExpenses.first).amountText == "3000")
    }

    // MARK: Scanning

    private func scan() -> ScanModel {
        ScanModel(hangout: trip, service: receipts, helper: .none) { data, exponent in
            let text = String(decoding: data, as: UTF8.self)
            // Marks which decimals it was read with.
            return .init(photo: data, rows: (text.components(separatedBy: ";") + ["read with \(exponent)"]).map { ReceiptRow(text: $0) })
        }
    }

    @Test func aScannedReceiptInFrancsAsksWhatItCost() async throws {
        let model = scan()
        let swiss = Data("Berghotel;Latte CHF 9.00;Gloki CHF 5.00;Total CHF 14.00;Entspricht in Euro 9.30 EUR".utf8)
        try await model.add([swiss])
        #expect(model.receipts[0].cost.currencyCode == "CHF" && model.receipts[0].totalText == "14")
        #expect(!model.canSave && model.combinedTotal == nil && model.warning(for: model.receipts[0]) == "What was it in USD?")
        #expect(model.likelyCurrencies(for: model.receipts[0]) == ["USD", "CHF"])
        model.receipts[0].typeCost("15.70")
        #expect(model.canSave && model.combinedTotal == Money(minor: 1_570))

        // Another one in the same go starts from the same rate, and one in dollars isn't touched.
        try await model.add([Data("Bar;Beer CHF 7.00;Total CHF 7.00".utf8)])
        try await model.add([Data("Diner;Fries 4.00;Total 4.00".utf8)])
        #expect(model.receipts.map { $0.cost.cost } == [Money(minor: 1_570), Money(minor: 785), Money(minor: 400)])
        // A corrected total keeps what the bank took.
        model.receipts[0].totalText = "14.50"
        #expect(model.receipts[0].cost.cost == Money(minor: 1_570))
        model.receipts[0].totalText = "14"
        try model.save()
        #expect(trip.orderedExpenses.map(\.totalMinor) == [1_570, 785, 400])
        #expect(trip.orderedExpenses.map { $0.bill?.total.minor } == [1_400, 700, nil])
        #expect(trip.orderedExpenses[0].itemDrafts.map(\.amount.minor) == [900, 500])

        // Later that night, the rate is remembered.
        let later = scan()
        try await later.add([swiss])
        #expect(later.receipts[0].cost.cost == Money(minor: 1_570) && later.canSave)
    }

    @Test func yourWordOnTheCurrencyWins() async throws {
        let model = scan()
        try await model.add([Data("Diner;Fries CHF 4.00;Total CHF 4.00".utf8)])
        await model.setCurrency("USD", of: model.receipts[0].id)
        #expect(model.receipts[0].cost.cost == Money(minor: 400) && model.canSave)
        try await model.add([Data("Diner;Fries CHF 4.00;Total CHF 4.00".utf8)], to: model.receipts[0].id)
        #expect(!model.receipts[0].cost.isForeign, "another photo doesn't undo it")
        // Other decimals mean reading the numbers again.
        await model.setCurrency("JPY", of: model.receipts[0].id)
        #expect(model.receipts[0].cost.currencyCode == "JPY" && !model.canSave)
    }

    @Test func yenAreReadWithoutCents() async throws {
        let model = scan()
        try await model.add([Data("Ramen Bar;Ramen JPY 1200;Gyoza JPY 600;Total JPY 1800".utf8)])
        let receipt = model.receipts[0]
        #expect(receipt.text.contains("read with 0") && receipt.totalText == "1800")
        #expect(receipt.items.map(\.amountText) == ["1200", "600"] && model.gap(in: receipt) == nil)
    }

    // MARK: Backups and sharing

    @Test func backupsKeepTheBill() throws {
        let model = editor()
        model.amountText = "54.50"
        model.setCurrency("CHF")
        model.typeCost("61.04")
        try model.save()
        let export = ExportService(context: container.mainContext, hangouts: hangouts)
        let archive = try export.archive()
        #expect(archive.version == 8 && archive.hangouts[0].expenses[0].billCurrencyCode == "CHF")

        func restore(_ change: (inout ExportArchive) -> Void) throws -> ForeignBill? {
            var copy = archive
            change(&copy)
            let other = try AppEnvironment.makeModelContainer(inMemory: true)
            let importer = ImportService(context: other.mainContext, people: PeopleService(context: other.mainContext))
            _ = try importer.restore(try importer.read(ExportService.encoder().encode(copy)), mode: .replace)
            return try other.mainContext.fetch(FetchDescriptor<Expense>()).first?.bill
        }
        #expect(try restore { _ in } == ForeignBill(currencyCode: "CHF", total: Money(minor: 5_450)))
        // Made by 0.21, before there were other currencies.
        #expect(try restore {
            $0.version = 7
            $0.hangouts[0].expenses[0].billCurrencyCode = nil
            $0.hangouts[0].expenses[0].billTotalMinor = nil
        } == nil)
        #expect(throws: ImportService.ImportError.self) { try restore { $0.hangouts[0].expenses[0].billTotalMinor = nil } }
        #expect(throws: ImportService.ImportError.self) { try restore { $0.hangouts[0].expenses[0].billTotalMinor = -5 } }
        #expect(throws: ImportService.ImportError.self) { try restore { $0.hangouts[0].expenses[0].billCurrencyCode = "francs" } }

        let card = ShareCard(hangout: trip, calculation: hangouts.calculate(trip), instructions: "", locale: Locale(identifier: "en_US"))
        #expect(card.items[0].amount == "$61.04" && card.items[0].note?.contains("54.50") == true && card.total == "$61.04")
    }
}
