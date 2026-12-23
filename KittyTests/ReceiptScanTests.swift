import CoreGraphics
import CoreText
import Foundation
import SplitKit
import SwiftData
import Testing
@testable import Kitty

@Suite("Reading receipts")
struct ReceiptScanTests {
    /// Rows as text pieces, with prices far to the right as Vision finds them.
    private func lines(_ rows: [String]) -> [TextLine] {
        rows.enumerated().flatMap { index, row -> [TextLine] in
            let y = CGFloat(index) / CGFloat(rows.count), height = 0.7 / CGFloat(rows.count)
            let parts = row.components(separatedBy: "|")
            return parts.enumerated().map { column, text in
                TextLine(text: text, box: CGRect(x: column == 0 ? 0 : 0.8, y: y + CGFloat(column) * height * 0.1, width: 0.2, height: height))
            }
        }
    }

    private func parse(_ rows: [String], exponent: Int = 2) -> ScannedReceipt {
        ReceiptParser(exponent: exponent).parse(lines(rows))
    }

    private func items(_ receipt: ScannedReceipt) -> [String] { receipt.items.map { "\($0.title) \($0.amount.minor)" } }

    @Test func anOrdinaryReceipt() {
        let receipt = parse([
            "THE CORNER BISTRO", "12 High Street", "Tel 0123 456 789", "Table 4|Guests 3", "22/12/2026 19:42", "Order #1182",
            "2 x Burger|$24.00", "Caesar Salad|$11.50", "1 Fries (large)|$4.25", "Lemonade 3 @ 3.00|$9.00",
            "Subtotal|$48.75", "Tax 8%|$3.90", "Tip|$9.00", "TOTAL|$61.65", "VISA ****4242|$61.65", "Change|$0.00", "Thank you!",
        ])
        #expect(receipt.merchant == "THE CORNER BISTRO")
        #expect(items(receipt) == ["Burger 2400", "Caesar Salad 1150", "Fries (large) 425", "Lemonade 900"])
        #expect(receipt.subtotal == Money(minor: 4875))
        #expect(receipt.tax == Money(minor: 390))
        #expect(receipt.tip == Money(minor: 900))
        #expect(receipt.total == Money(minor: 6165))
        #expect(receipt.missing == .zero)
    }

    @Test func takaWithoutPaisa() {
        let receipt = parse(["Star Kabab", "Item Qty Price", "Kacchi Biryani 2|1,300", "Borhani 4|৳240/-", "Sub Total|1,540",
                             "VAT 5%|77", "Service Charge|154", "Net Payable|1,771"])
        #expect(items(receipt) == ["Kacchi Biryani 130000", "Borhani 24000"])
        #expect(receipt.total == Money(minor: 177_100))
        #expect(receipt.tip == Money(minor: 15_400))
        #expect(receipt.missing == .zero)
    }

    @Test func commasForCentsAndNoCents() {
        let euro = parse(["Trattoria Roma", "Pizza Margherita|9,50 €", "Tiramisu|1.006,00", "Totale|", "Total|1.015,50 €"])
        #expect(items(euro) == ["Pizza Margherita 950", "Tiramisu 100600"])
        #expect(euro.total == Money(minor: 101_550))
        let yen = parse(["Ramen Ya", "Ramen|¥1,200", "Gyoza|¥450", "Total|¥1,650"], exponent: 0)
        #expect(items(yen) == ["Ramen 1200", "Gyoza 450"])
        #expect(yen.total == Money(minor: 1650))
    }

    @Test func discountsWrappedNamesAndNoPrintedTotal() {
        let receipt = parse(["Cafe Nine", "Grilled chicken with herbs", "and potatoes|14.00", "Slow cooked beef", "|18.00",
                             "Loyalty|-2.00", "Discount|(3.00)", "Tax|2.70"])
        #expect(items(receipt) == ["and potatoes 1400", "Slow cooked beef 1800"])
        #expect(receipt.discount == Money(minor: 500))
        #expect(receipt.total == Money(minor: 2970), "worked out: 32 + 2.70 - 5")
    }

    @Test func saysWhenItemsAreMissing() {
        #expect(parse(["Bar", "Beer|5.00", "Subtotal|12.00", "Total|12.00"]).missing == Money(minor: 700))
        #expect(parse(["Just words", "and more"]).items.isEmpty)
        #expect(ReceiptParser(exponent: 2).parse([]) == ScannedReceipt())
    }

    /// iOS 18 finds slanted text but calls it level: upright boxes, at slanted places.
    @Test(arguments: -10...10) func aSlantIsFoundEvenWhenTheTextLooksLevel(degrees: Int) {
        let rows = ["CAFE", "Tea 1.00", "Green salad 2.00", "Pie 3.00", "Lamb shank 4.00", "Rice 5.00", "Subtotal 15.00", "Total 15.00"]
        let size = CGSize(width: 1000, height: 1000)
        let turn = CGAffineTransform(translationX: 500, y: 500).rotated(by: CGFloat(degrees) * .pi / 180).translatedBy(x: -500, y: -500)
        func piece(_ text: String, minX: CGFloat, y: CGFloat) -> (String, CGPoint, CGPoint, CGPoint, CGPoint) {
            let width = CGFloat(text.count) * 18, centre = CGPoint(x: minX + width / 2, y: y).applying(turn)
            let box = CGRect(x: (centre.x - width / 2) / 1000, y: (centre.y - 15) / 1000, width: width / 1000, height: 0.03)
            return (text, CGPoint(x: box.minX, y: box.maxY), CGPoint(x: box.maxX, y: box.maxY),
                    CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY))
        }
        let found = rows.enumerated().flatMap { index, row in
            let y = 800 - CGFloat(index) * 60, words = row.split(separator: " ")
            guard words.count > 1 else { return [piece(row, minX: 150, y: y)] }
            let price = String(words.last!), name = words.dropLast().joined(separator: " ")
            return [piece(name, minX: 150, y: y), piece(price, minX: 850 - CGFloat(price.count) * 18, y: y)]
        }
        #expect(ReceiptParser.rows(ReceiptReader.straightened(found, size: size)) == rows)
    }

    // MARK: From a picture

    /// Draws a till receipt, optionally held at an angle, on a grey table.
    private func picture(_ rows: [(String, String)], degrees: CGFloat) throws -> CGImage {
        let size = CGSize(width: 1400, height: 240 + rows.count * 62)
        let context = try #require(CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(CGColor(gray: 0.55, alpha: 1))
        context.fill(CGRect(origin: .zero, size: size))
        context.translateBy(x: size.width / 2, y: size.height / 2)
        context.rotate(by: degrees * .pi / 180)
        context.translateBy(x: -450, y: -size.height / 2)
        context.setFillColor(CGColor(gray: 0.97, alpha: 1))
        context.fill(CGRect(x: 0, y: 40, width: 900, height: size.height - 80))
        let font = CTFontCreateWithName("Menlo" as CFString, 34, nil)
        func draw(_ text: String, x: CGFloat, y: CGFloat, right: Bool) {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0.15, alpha: 1),
            ]))
            context.textPosition = CGPoint(x: right ? x - CTLineGetTypographicBounds(line, nil, nil, nil) : x, y: y)
            CTLineDraw(line, context)
        }
        for (index, row) in rows.enumerated() {
            let y = size.height - 140 - CGFloat(index) * 62
            draw(row.0, x: 50, y: y, right: false)
            draw(row.1, x: 850, y: y, right: true)
        }
        return try #require(context.makeImage())
    }

    @Test(arguments: [0, 2, 4, -4, -7]) func readsAPhotoEvenAtAnAngle(degrees: Int) async throws {
        let image = try picture([
            ("GREEN GARDEN", ""), ("Table 12", ""), ("Margherita pizza", "14.50"), ("2 Lemonade", "7.00"), ("Mushroom risotto", "16.25"),
            ("Tiramisu", "6.80"), ("Subtotal", "44.55"), ("Tax", "3.56"), ("Service charge", "4.46"), ("TOTAL", "52.57"),
        ], degrees: CGFloat(degrees))
        let receipt = ReceiptParser(exponent: 2).parse(try await ReceiptReader.lines(in: [image]))
        #expect(items(receipt) == ["Margherita pizza 1450", "Lemonade 700", "Mushroom risotto 1625", "Tiramisu 680"])
        #expect(receipt.merchant == "GREEN GARDEN")
        #expect(receipt.total == Money(minor: 5257))
        #expect(receipt.missing == .zero)
    }
}

@MainActor
@Suite("Scanning into a hangout")
struct ScanModelTests {
    let container: ModelContainer
    let hangouts: HangoutService
    let receipts: ReceiptService
    let me: Person, ana: Person, rafi: Person
    let night: Hangout

    init() throws {
        container = try AppEnvironment.makeModelContainer(inMemory: true)
        let people = PeopleService(context: container.mainContext)
        hangouts = HangoutService(context: container.mainContext)
        receipts = ReceiptService(context: container.mainContext, hangouts: hangouts)
        me = try people.ensureMe()
        ana = try people.add(name: "Ana")
        rafi = try people.add(name: "Rafi")
        night = try hangouts.create(title: "Night", date: .now, people: [me, ana, rafi], currencyCode: "USD")
    }

    /// Photos are stood in for by their text: "Bar;Beer|5.00;Total|5.00".
    private func model() -> ScanModel {
        ScanModel(hangout: night, service: receipts) { data in
            guard let text = String(data: data, encoding: .utf8), !text.isEmpty else { throw ServiceError.notAPhoto }
            let rows = text.components(separatedBy: ";")
            return (data, rows.enumerated().flatMap { index, row in
                row.components(separatedBy: "|").enumerated().map { column, piece in
                    TextLine(text: piece, box: CGRect(x: Double(column) * 0.8, y: Double(index) * 0.1, width: 0.2, height: 0.05))
                }
            })
        }
    }

    private func photo(_ text: String) -> Data { Data(text.utf8) }

    @Test func severalReceiptsBecomeExpensesWithHistory() async throws {
        let model = model()
        try await model.add([photo("GREEN GARDEN;Steak|60.00;Salad|30.00;Tax|9.00;Total|99.00"), photo("Bar Nine;Beer|12.00;Total|12.00")])
        #expect(model.receipts.map(\.title) == ["Green Garden", "Bar Nine"])
        #expect(model.combinedTotal == Money(minor: 11_100))
        model.receipts[0].items[0].members = [ana.id]
        #expect(model.who(had: model.receipts[0].items[0]) == "Ana")
        #expect(model.receipts.allSatisfy { model.warning(for: $0) == nil })

        try model.save()
        #expect(model.receipts.isEmpty)
        #expect(night.totalMinor == 11_100)
        let result = try hangouts.calculate(night).get()
        // Steak with its tax 66, a third of the salad's 33, a third of the beer.
        #expect(result.totals[MemberID(ana.id)] == Money(minor: 6600 + 1100 + 400))
        #expect(result.totals[MemberID(rafi.id)] == Money(minor: 1100 + 400))

        let kept = (night.receipts ?? []).sorted { $0.totalMinor > $1.totalMinor }
        #expect(kept.map(\.merchant) == ["Green Garden", "Bar Nine"])
        #expect(kept[0].text.contains("Steak 60.00"))
        #expect(receipts.expense(for: kept[0])?.title == "Green Garden")

        try receipts.delete(kept[0])
        #expect(night.totalMinor == 11_100, "deleting the photo keeps the expense")
        #expect(night.receipts?.count == 1)
    }

    @Test func aLongReceiptInTwoPhotos() async throws {
        let model = model()
        try await model.add([photo("Big Shop;Bread|3.00;Milk|2.00"), photo("Eggs|4.00;Subtotal|9.00;Total|9.00")])
        #expect(model.warning(for: model.receipts[1]) != nil, "half a receipt doesn't add up")
        model.joinPrevious(model.receipts[1].id)
        #expect(model.receipts.count == 1)
        #expect(model.receipts[0].items.map(\.title) == ["Bread", "Milk", "Eggs"])
        #expect(model.receipts[0].pages.count == 2)
        #expect(model.warning(for: model.receipts[0]) == nil)
        #expect(model.combinedTotal == Money(minor: 900))
    }

    @Test func badPhotosAndMissingTotals() async throws {
        let model = model()
        await #expect(throws: ServiceError.notAPhoto) { try await model.add([Data(), photo("Somewhere;no prices here")]) }
        #expect(model.receipts.count == 1, "the readable one is kept")
        #expect(model.reading == 0)
        #expect(!model.canSave)
        #expect(throws: ServiceError.invalidAmount) { try model.save() }
        model.receipts[0].totalText = "30"
        #expect(model.canSave)
        try model.save()
        #expect(try hangouts.calculate(night).get().totals[MemberID(ana.id)] == Money(minor: 1000), "no items: split equally")
    }

    @Test func receiptsAreInBackups() async throws {
        let model = model()
        try await model.add([photo("Bar Nine;Beer|12.00;Total|12.00")])
        try model.save()
        let export = ExportService(context: container.mainContext, hangouts: hangouts)
        let other = try ImportTests.Store()
        try other.importer.restore(other.importer.read(export.json()), mode: .replace)
        let copy = try #require(try other.container.mainContext.fetch(FetchDescriptor<ReceiptRecord>()).first)
        #expect(copy.merchant == "Bar Nine")
        #expect(copy.text.contains("Beer 12.00"))
        #expect(copy.hangout?.title == "Night")
    }
}
