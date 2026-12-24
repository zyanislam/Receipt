import CoreGraphics
import CoreImage
import CoreText
import Foundation
import SplitKit
import SwiftData
import Testing
@testable import Receipt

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

    struct Layout: CustomTestStringConvertible, Sendable {
        var name: String, rows: [String], expected: [String]
        var testDescription: String { name }
    }

    /// Layouts from real tills. Each adds up to 1000.
    private static let layouts: [Layout] = [
        Layout(name: "the count under the name", rows: ["Kacchi Biryani", "2.000 PCS x 450.00|900.00", "Water", "1 pc @ 100.00|100.00"], expected: ["Kacchi Biryani 90000", "Water 10000"]),
        Layout(name: "tax marks", rows: ["Kacchi|900.00 T1", "Water|100.00 VT"], expected: ["Kacchi 90000", "Water 10000"]),
        Layout(name: "gaps and dots", rows: ["Kacchi....|900. 00", "Water|100.00."], expected: ["Kacchi 90000", "Water 10000"]),
        Layout(name: "misread zeros", rows: ["Kacchi|900.0", "Water|1OO.OO"], expected: ["Kacchi 90000", "Water 10000"]),
        Layout(name: "specks and look-alikes", rows: ["Kacchi", "2 х 450.0ł|900.00ł", "Water|100.00i"], expected: ["Kacchi 90000", "Water 10000"]),
        Layout(name: "line numbers and codes", rows: ["1. Kacchi|2|450.00|900.00", "2) 10023 Water|1|100.00|100.00"], expected: ["Kacchi 90000", "Water 10000"]),
        Layout(name: "more columns", rows: ["Kacchi|2|450.00|0.00|900.00", "Water|1|100.00|5%|100.00"], expected: ["Kacchi 90000", "Water 10000"]),
        Layout(name: "a number in the name", rows: ["Coca Cola 250", "2 x 450.00|900.00", "Water|100.00"], expected: ["Coca Cola 250 90000", "Water 10000"]),
    ]

    @Test(arguments: layouts) func tillLayouts(layout: Layout) {
        let receipt = parse(["Star Kabab"] + layout.rows + ["Subtotal|1000.00", "Total|1000.00"])
        #expect(items(receipt) == layout.expected)
        #expect(receipt.addsUp)
    }

    @Test func aSwissReceipt() {
        let receipt = parse(["Berghotel", "Grosse Scheidegg", "Rech.Nr. 4572|30.07.2007/13:29:17", "Bar|Tisch 7/01",
                             "2xLatte Macchiato à|4.50|CHF 9.00", "1xGloki|5.00|CHF 5.00", "IxSchweinschnitzel à|22.00|CHF 22.00",
                             "1xChässpätzli|18.50|CHF 18.50", "Total :|CHF 54.50", "Incl. 7.6% MwSt|54.50 CHF:|3.85",
                             "Entspricht in Euro|36.33 EUR", "Tel. :|033 853 67 16"])
        #expect(items(receipt) == ["Latte Macchiato 900", "Gloki 500", "Schweinschnitzel 2200", "Chässpätzli 1850"])
        #expect(receipt.total == Money(minor: 5450))
        #expect(receipt.addsUp, "the tax is in the prices")
    }

    /// Lines it isn't sure about are added only when they're exactly what's missing.
    @Test func thePrintedTotalSettlesDoubts() {
        #expect(items(parse(["Bar", "Date Shake|200.00", "Beer|800.00", "Total|1000.00"])) == ["Date Shake 20000", "Beer 80000"])
        #expect(items(parse(["Bar", "??|200.00", "Beer|800.00", "Total|1000.00"])) == ["Item 20000", "Beer 80000"])
        #expect(items(parse(["Bar", "Wine|200", "Beer|500.00", "Tea|300.00", "Total|1000.00"])) == ["Wine 20000", "Beer 50000", "Tea 30000"])
        let unsure = parse(["Bar", "Order|48.00", "Beer|800.00", "Total|1000.00"])
        #expect(items(unsure) == ["Beer 80000"])
        #expect(unsure.missing == Money(minor: 20_000))
    }

    @Test func theReadingThatAddsUpWins() {
        let right = parse(["Bar", "Beer|5.00", "Total|5.00"])
        let close = parse(["Bar", "Beer|5.00", "Tea|2.00", "Total|8.00"])
        let far = parse(["Bar", "Beer|5.00", "Total|20.00"])
        let unprinted = parse(["Bar", "Beer|5.00", "Tea|2.00", "Pie|3.00"])
        #expect(right.isBetterRead(than: close) && close.isBetterRead(than: far) && far.isBetterRead(than: unprinted))
        #expect(!unprinted.addsUp, "nothing to compare with")
        #expect(!right.isBetterRead(than: right))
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

    /// Held at an angle the far side is smaller, so columns drift apart: every item used to end up on one line.
    @Test func readsColumnsSeenFromTheSide() async throws {
        let flat = CIImage(cgImage: try picture([
            ("Berghotel", ""), ("Grosse Scheidegg", ""), ("Rech.Nr. 4572", "Tisch 7/01"), ("2xLatte Macchiato   4.50 CHF", "9.00"),
            ("1xGloki             5.00 CHF", "5.00"), ("1xSchnitzel        22.00 CHF", "22.00"), ("1xRoesti           18.50 CHF", "18.50"),
            ("Total :", "CHF 54.50"), ("Incl. 7.6% MwSt", "3.85"),
        ], degrees: 0))
        let width = flat.extent.width, height = flat.extent.height, t = width * 0.12
        let seen = flat.applyingFilter("CIPerspectiveTransform", parameters: [
            "inputTopLeft": CIVector(x: t, y: height - t * 0.4), "inputTopRight": CIVector(x: width - t * 0.7, y: height),
            "inputBottomLeft": CIVector(x: 0, y: 0), "inputBottomRight": CIVector(x: width, y: t * 0.5),
        ])
        let table = CIImage(color: CIColor(red: 0.3, green: 0.25, blue: 0.2)).cropped(to: seen.extent.insetBy(dx: -80, dy: -80))
        let photo = try #require(CIContext().createCGImage(seen.composited(over: table), from: table.extent))
        let receipt = ReceiptParser(exponent: 2).parse(try await ReceiptReader.lines(in: photo, exponent: 2))
        #expect(receipt.items.map(\.amount.minor) == [900, 500, 2200, 1850])
        #expect(receipt.items.first?.title == "Latte Macchiato")
        #expect(receipt.total == Money(minor: 5450))
    }

    /// Read whole, a page this tall loses most of its lines.
    @Test func readsALongReceipt() async throws {
        let names = ["Kacchi", "Rezala", "Roast", "Borhani", "Naan", "Korma", "Salad", "Water", "Firni", "Kabab", "Lassi", "Soup"]
        let list = (0..<36).map { (name: "\(names[$0 % 12]) \(["small", "large", "special"][$0 / 12])", price: 60 + ($0 * 37) % 640) }
        let sum = list.map(\.price).reduce(0, +)
        let rows = [("STAR KABAB", "")] + list.flatMap { [($0.name, ""), ("  1 x \($0.price).00", "\($0.price).00")] } + [("Total", "\(sum).00")]
        let receipt = ReceiptParser(exponent: 2).parse(try await ReceiptReader.lines(in: picture(rows, degrees: 0), exponent: 2))
        #expect(receipt.items.map(\.amount.minor) == list.map { Int64($0.price * 100) })
        #expect(receipt.addsUp)
    }

    @Test func stripsCoverThePageOnce() {
        for height in [500.0, 1000, 2400, 6000] {
            let strips = ReceiptReader.strips(of: CGSize(width: 1000, height: height))
            for y in stride(from: 0.5, to: height, by: 7) {
                let owners = strips.filter { $0.owns.contains(y) }
                #expect(owners.count == 1)
                #expect(owners[0].area.minY <= y && owners[0].area.maxY >= y)
            }
        }
    }

    @Test(arguments: [0, 2, 4, -4, -7]) func readsAPhotoEvenAtAnAngle(degrees: Int) async throws {
        let image = try picture([
            ("GREEN GARDEN", ""), ("Table 12", ""), ("Margherita pizza", "14.50"), ("2 Lemonade", "7.00"), ("Mushroom risotto", "16.25"),
            ("Tiramisu", "6.80"), ("Subtotal", "44.55"), ("Tax", "3.56"), ("Service charge", "4.46"), ("TOTAL", "52.57"),
        ], degrees: CGFloat(degrees))
        let receipt = ReceiptParser(exponent: 2).parse(try await ReceiptReader.lines(in: image, exponent: 2))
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
        ScanModel(hangout: night, service: receipts) { data, _ in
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

    // MARK: Items kept with the expense

    private func editor(_ expense: Expense) -> ExpenseEditorModel {
        ExpenseEditorModel(hangout: night, expense: expense, service: hangouts)
    }

    @Test func itemsStayWithTheExpense() async throws {
        let model = model()
        try await model.add([photo("GREEN GARDEN;Steak|60.00;Salad|30.00;Tax|9.00;Total|99.00")])
        model.receipts[0].items[1].title = " House salad "
        model.receipts[0].items.append(.init(title: "", amountText: "2"))
        model.receipts[0].items.append(.init(title: "No price", amountText: ""))
        try model.save()
        let expense = try #require(night.orderedExpenses.first)
        #expect(expense.orderedItems.map(\.title) == ["Steak", "House salad", "Item"], "as you checked them, without the empty one")
        #expect(expense.orderedItems.map(\.amountMinor) == [6_000, 3_000, 200])

        // Editing the expense leaves the list alone; only the difference follows the total.
        let editor = editor(expense)
        #expect(editor.besidesItems == Money(minor: 700))
        editor.amountText = "80"
        #expect(editor.besidesItems == Money(minor: -1_200), "less than the items: a discount")
        editor.amountText = "92"
        #expect(editor.besidesItems == nil)
        editor.amountText = ""
        #expect(editor.besidesItems == nil)
        editor.amountText = "120"
        try editor.save()
        #expect(expense.totalMinor == 12_000)
        #expect(expense.orderedItems.count == 3)

        // The photo can go; the list doesn't.
        try receipts.delete(try #require(night.receipts?.first))
        #expect(expense.orderedItems.count == 3)
        try hangouts.delete(expense)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<ExpenseItem>()) == 0, "nothing left behind")
    }

    /// A scanned expense: steak 60 for Ana, salad 30, tax 9.
    private func scanned() async throws -> Expense {
        let model = model()
        try await model.add([photo("GREEN GARDEN;Steak|60.00;Salad|30.00;Tax|9.00;Total|99.00")])
        model.receipts[0].items[0].members = [ana.id]
        try model.save()
        return try #require(night.orderedExpenses.first)
    }

    private func list(_ expense: Expense) -> [String] { expense.orderedItems.map { "\($0.title) \($0.amountMinor)" } }

    @Test func fixingItemsAfterSaving() async throws {
        let expense = try await scanned()
        let editor = editor(expense)
        #expect(editor.showsItems)
        editor.items[0].title = " Rib eye "
        editor.items[0].amountText = "55.5"
        editor.items[0].members = []
        editor.addItem()
        editor.items[2].title = "Bread"
        editor.items[2].amountText = "4"
        #expect(editor.besidesItems == Money(minor: 9_900 - 5_550 - 3_000 - 400))
        try editor.save()
        #expect(list(expense) == ["Rib eye 5550", "Salad 3000", "Bread 400"])

        let again = self.editor(expense)
        again.removeItem(again.items[1].id)
        try again.save()
        #expect(list(expense) == ["Rib eye 5550", "Bread 400"])
        #expect(try container.mainContext.fetchCount(FetchDescriptor<ExpenseItem>()) == 2, "nothing left behind")
        #expect(expense.totalMinor == 9_900)
    }

    @Test func untouchedItemsAreNotRewritten() async throws {
        let expense = try await scanned()
        let ids = expense.orderedItems.map(\.id)
        let editor = editor(expense)
        editor.title = "Garden"
        editor.addItem()
        try editor.save()
        #expect(expense.title == "Garden")
        #expect(expense.orderedItems.map(\.id) == ids, "an empty new row isn't a change")
    }

    @Test func anItemNeedsAPrice() async throws {
        let expense = try await scanned()
        let editor = editor(expense)
        for text in ["", "abc", "0", "-3"] {
            editor.items[0].amountText = text
            #expect(editor.itemsProblem != nil && !editor.canSave, "\(text)")
            #expect(editor.problem == nil, "the split itself is fine, so it still shows")
        }
        #expect(editor.share(for: ana.id).isPositive)
        editor.items[0].amountText = "60"
        #expect(editor.canSave)
        editor.items[0].title = ""
        try editor.save()
        #expect(list(expense) == ["Item 6000", "Salad 3000"], "a price without a name is kept")
    }

    // MARK: Items and who had them

    private func owes(_ expense: Expense) throws -> [Int64] {
        let shares = try hangouts.calculate(night).get().expenseShares[ExpenseID(expense.id)]!
        return [me, ana, rafi].map { shares[MemberID($0.id)]!.minor }
    }

    /// E16 through the app: scan, fix the price, and everyone's part follows.
    @Test func fixingAPriceChangesWhatPeopleOwe() async throws {
        let expense = try await scanned()
        #expect(expense.itemsDecide && expense.rules?.isEmpty == true, "who had what is stored, not what it comes to")
        #expect(try owes(expense) == [1_100, 7_700, 1_100])

        let editor = editor(expense)
        #expect(editor.who(had: editor.items[0]) == "Ana" && editor.who(had: editor.items[1]) == nil)
        #expect(editor.ruleSummary(for: ana.id) == "Steak")
        #expect(editor.receiptItems(of: ana.id).map(\.amount) == [Money(minor: 6_600)])
        editor.items[0].amountText = "50"
        #expect(editor.share(for: ana.id) == Money(minor: 7_425), "shown before saving")
        #expect(try owes(expense) == [1_100, 7_700, 1_100])
        try editor.save()
        #expect(try owes(expense) == [1_238, 7_425, 1_237])

        // The same editor can change its mind.
        editor.items[0].amountText = "60"
        try editor.save()
        #expect(try owes(expense) == [1_100, 7_700, 1_100])

        // Two people had it after all, and the tip came later.
        let again = self.editor(expense)
        again.items[0].amountText = "60"
        again.items[0].members.insert(rafi.id)
        again.amountText = "108"
        #expect(again.ruleSummary(for: rafi.id) == "Steak ÷2")
        try again.save()
        #expect(try owes(expense) == [1_200, 4_800, 4_800])
    }

    @Test func rulesSetByHandWinOverItems() async throws {
        let expense = try await scanned()
        let editor = editor(expense)
        editor.setRules(MemberRules(share: .fixed(Money(minor: 900))), for: ana.id)
        #expect(editor.receiptItems(of: ana.id).isEmpty)
        try editor.save()
        #expect(try owes(expense) == [4_500, 900, 4_500], "her steak is shared by the others")
        let again = self.editor(expense)
        again.setRules(MemberRules(extras: [.init(title: "Taxi", amount: Money(minor: 900))]), for: ana.id)
        #expect(again.ruleSummary(for: ana.id) == "Steak · Taxi")
        try again.save()
        #expect(try owes(expense) == [1_000, 7_900, 1_000], "900 by hand, 6000 for the steak, 1000 of the salad")
    }

    /// As 0.18 saved it: the parts are rules, and the list was only to look at.
    @Test func olderScansDoNotMove() throws {
        let expense = try hangouts.save(ExpenseDraft(
            id: UUID(), title: "Old scan", total: Money(minor: 9_900), payerID: me.id, participantIDs: Set(night.memberIDs),
            memberRules: [ana.id: MemberRules(extras: [.init(title: "Steak", amount: Money(minor: 6_600))])],
            items: [ItemDraft(title: "Steak", amount: Money(minor: 6_000)), ItemDraft(title: "Salad", amount: Money(minor: 3_000))]), in: night)
        #expect(!expense.itemsDecide)
        #expect(try owes(expense) == [1_100, 7_700, 1_100])
        let editor = editor(expense)
        #expect(!editor.itemsDecide && editor.receiptItems(of: ana.id).isEmpty)
        editor.items[0].amountText = "50"
        try editor.save()
        #expect(list(expense) == ["Steak 5000", "Salad 3000"])
        #expect(!expense.itemsDecide)
        #expect(try owes(expense) == [1_100, 7_700, 1_100])
    }

    @Test func aPaymentStaysWhenAPriceIsFixed() async throws {
        let expense = try await scanned()
        let owed = try #require(try hangouts.calculate(night).get().transfers.first { $0.from == MemberID(ana.id) })
        try hangouts.checkOff(owed, in: night)
        let editor = editor(expense)
        editor.items[0].amountText = "50"
        try editor.save()
        #expect(night.payments?.first?.amountMinor == 7_700)
        #expect(try hangouts.calculate(night).get().net[MemberID(ana.id)] == Money(minor: 275), "she paid too much, so it's owed back")
    }

    @Test func someoneWhoHadAnItemCannotBeRemoved() async throws {
        let expense = try await scanned()
        #expect(!hangouts.canRemove(ana, from: night))
        #expect(hangouts.canRemove(rafi, from: night))
        let editor = editor(expense)
        editor.items[0].members = []
        try editor.save()
        #expect(hangouts.canRemove(ana, from: night))
    }

    @Test func whoHadWhatIsInBackups() async throws {
        _ = try await scanned()
        let export = ExportService(context: container.mainContext, hangouts: hangouts)
        let other = try ImportTests.Store()
        try other.importer.restore(other.importer.read(export.json()), mode: .replace)
        let copy = try #require(try other.container.mainContext.fetch(FetchDescriptor<Hangout>()).first)
        let shares = try HangoutService(context: other.container.mainContext).calculate(copy).get().totals
        #expect(shares.values.map(\.minor).sorted() == [1_100, 1_100, 7_700])

        var older = try export.archive()
        older.version = 6
        older.hangouts[0].expenses[0].itemsDecide = nil
        older.hangouts[0].expenses[0].items = [.init(title: "Steak", amountMinor: 6_000)]
        let third = try ImportTests.Store()
        try third.importer.restore(older, mode: .replace)
        #expect(try third.container.mainContext.fetch(FetchDescriptor<Expense>()).first?.itemsDecide == false)
        var broken = try export.archive()
        broken.hangouts[0].expenses[0].items?[0].memberIDs = [UUID()]
        #expect(throws: ImportService.ImportError.self) { try other.importer.restore(broken, mode: .merge) }
    }

    /// Scans from before 0.18.0 have a receipt but no list.
    @Test func anOldScanCanGetAList() async throws {
        let expense = try await scanned()
        for item in expense.items ?? [] { container.mainContext.delete(item) }
        try container.mainContext.save()
        let editor = editor(expense)
        #expect(editor.items.isEmpty && editor.showsItems && editor.receiptPhoto != nil)
        editor.addItem()
        editor.items[0].title = "Steak"
        editor.items[0].amountText = "60"
        try editor.save()
        #expect(list(expense) == ["Steak 6000"])

        let typed = try hangouts.save(ExpenseDraft(id: UUID(), title: "Cab", total: Money(minor: 900), payerID: me.id,
                                                   participantIDs: Set(night.memberIDs)), in: night)
        #expect(!self.editor(typed).showsItems, "typed in by hand")
        #expect(!ExpenseEditorModel(hangout: night, expense: nil, service: hangouts).showsItems)
    }

    @Test func aListAloneChangesNothing() throws {
        var draft = ExpenseDraft(id: UUID(), title: "Food", total: Money(minor: 9_000), payerID: me.id, participantIDs: Set(night.memberIDs))
        let expense = try hangouts.save(draft, in: night)
        #expect(editor(expense).items.isEmpty && editor(expense).besidesItems == nil, "typed in by hand")
        let before = try hangouts.calculate(night).get()
        draft.items = [ItemDraft(title: "Misread", amount: Money(minor: 999_999))]
        try hangouts.save(draft, in: night)
        #expect(try hangouts.calculate(night).get() == before)
        draft.items = [ItemDraft(title: "Read again", amount: Money(minor: 100))]
        try hangouts.save(draft, in: night)
        #expect(expense.orderedItems.map(\.title) == ["Read again"], "a new list replaces the old one")
    }

    @Test func itemsAreInBackupsAndOlderOnesStillOpen() async throws {
        let model = model()
        try await model.add([photo("Bar Nine;Beer|12.00;Nuts|3.00;Total|15.00")])
        try model.save()
        let export = ExportService(context: container.mainContext, hangouts: hangouts)
        let other = try ImportTests.Store()
        try other.importer.restore(other.importer.read(export.json()), mode: .replace)
        let copy = try #require(try other.container.mainContext.fetch(FetchDescriptor<Expense>()).first)
        #expect(copy.orderedItems.map(\.title) == ["Beer", "Nuts"])
        #expect(copy.orderedItems.map(\.amountMinor) == [1_200, 300])

        var older = try export.archive()
        older.version = 5
        older.hangouts[0].expenses[0].items = nil
        let third = try ImportTests.Store()
        try third.importer.restore(older, mode: .replace)
        #expect(try third.container.mainContext.fetch(FetchDescriptor<Expense>()).first?.items?.isEmpty == true)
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
