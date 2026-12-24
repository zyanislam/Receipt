import Foundation
import Observation
import SplitKit

/// Receipts being scanned into a hangout: what was read, who had what, and what they add up to.
/// All the photos of one go make one receipt. Nothing is saved until you've looked at it.
@MainActor
@Observable
final class ScanModel {
    struct Item: Identifiable, Equatable {
        var id = UUID()
        var title: String
        var amountText: String
        /// Who had it. Empty = everyone.
        var members: Set<UUID> = []
        /// What the app isn't sure about. Gone once you've looked.
        var doubt: ReceiptDoubt?
        /// The line on the photo.
        var strip: Data?
    }

    /// One photo, and what could be read on it.
    struct Page: Equatable, Sendable {
        var photo: Data
        var rows: [ReceiptRow]
    }

    struct Receipt: Identifiable, Equatable {
        var id = UUID()
        var scans: [Page]
        /// Every line, from all the photos together.
        var text: String
        var title: String
        /// The shop's name didn't read well.
        var titleDoubt: ReceiptDoubt?
        var titleStrip: Data?
        /// Without the model nobody has looked at the spelling.
        var namesChecked = true
        /// The printed total, in the receipt's own currency.
        var totalText: String { didSet { cost.setBill(total) } }
        /// The currency it's in, and what it came to in the hangout's.
        fileprivate(set) var cost: BillCost
        /// You picked the currency, so what's printed doesn't change it any more.
        fileprivate(set) var currencyIsYours = false
        var items: [Item]
        var payerID: UUID
        /// What the receipt says its items add up to.
        var printedItems: Money?
        /// A total or subtotal was printed, so there's something to compare with.
        var hasPrintedSum = false
        /// You said the difference is fine.
        var acceptsGap = false
        /// The photos look like more than one receipt: which belong together, by position.
        var separate: [[Int]] = []
        /// They still look like several, but you said it's one. Don't claim to be sure of the sums then.
        var isOneAnyway = false

        /// Photos as JPEGs, in order.
        var pages: [Data] { scans.map(\.photo) }

        /// For everything printed on it.
        var formatter: MoneyFormatter { cost.formatter }
        var total: Money? { formatter.money(from: totalText).flatMap { $0.isPositive ? $0 : nil } }
        func price(of item: Item) -> Money? { formatter.money(from: item.amountText).flatMap { $0.isPositive ? $0 : nil } }

        mutating func typeRate(_ text: String) { cost.typeRate(text) }
        mutating func typeCost(_ text: String) { cost.typeCost(text) }
    }

    /// Something to ask, one at a time.
    enum Question: Equatable, Identifiable {
        case total
        case shop
        case item(UUID)
        /// The items are this much short of what's printed, or over when it's negative.
        case gap(Money)

        var id: String {
            switch self {
            case .total: "total"
            case .shop: "shop"
            case .item(let id): id.uuidString
            case .gap: "gap"
            }
        }
    }

    enum Progress: Equatable {
        case reading(photo: Int, of: Int)
        case checking
    }

    /// Also gets the currency's decimal digits.
    typealias Reader = @Sendable (Data, Int) async throws -> Page

    let hangout: Hangout
    /// The hangout's currency. A receipt has its own.
    let formatter: MoneyFormatter
    var receipts: [Receipt] = []
    private(set) var progress: Progress?
    var isWorking: Bool { progress != nil }

    private let service: ReceiptService
    private let read: Reader
    private let helper: ReceiptHelper

    init(hangout: Hangout, service: ReceiptService, helper: ReceiptHelper = .onDevice, read: @escaping Reader = ScanModel.readPhoto) {
        self.hangout = hangout
        self.service = service
        self.helper = helper
        self.read = read
        formatter = hangout.formatter
    }

    var members: [Person] { hangout.orderedPeople }

    /// Call when scanning starts.
    func getReady() { helper.getReady() }

    // MARK: Adding

    /// Reads photos of one receipt: parts of a long one, or the same one again to read it better.
    /// - Parameter id: a receipt these are more photos of. Nil starts a new one.
    func add(_ photos: [Data], to id: UUID? = nil) async throws {
        guard !isWorking, !photos.isEmpty else { return }
        defer { progress = nil }
        var pages: [Page] = []
        for (index, photo) in photos.enumerated() {
            progress = .reading(photo: index + 1, of: photos.count)
            if let page = try? await read(photo, formatter.exponent) {
                // Yen have no cents and dinars have three: read it again the way its currency is written.
                let exponent = ReceiptParser.currency(in: page.rows.map(\.text)).map { MoneyFormatter(currencyCode: $0).exponent }
                if let exponent, exponent != formatter.exponent, let better = try? await read(photo, exponent) {
                    pages.append(better)
                } else {
                    pages.append(page)
                }
            }
        }
        if !pages.isEmpty {
            progress = .checking
            if let id, let old = receipts.first(where: { $0.id == id }) {
                let new = await receipt(from: old.scans + pages, replacing: old)
                if let index = receipts.firstIndex(where: { $0.id == id }) { receipts[index] = new }
            } else {
                receipts.append(await receipt(from: pages))
            }
        }
        if pages.count < photos.count { throw ServiceError.notAPhoto }
    }

    /// The photos were of different receipts after all.
    func separate(_ id: UUID) async {
        guard !isWorking, let index = receipts.firstIndex(where: { $0.id == id }), receipts[index].separate.count > 1 else { return }
        progress = .checking
        defer { progress = nil }
        let old = receipts[index]
        var parts: [Receipt] = []
        for group in old.separate {
            var part = await receipt(from: group.map { old.scans[$0] })
            part.payerID = old.payerID
            parts.append(part)
        }
        if let index = receipts.firstIndex(where: { $0.id == id }) { receipts.replaceSubrange(index...index, with: parts) }
    }

    /// It is one receipt, whatever it looks like.
    func keepTogether(_ id: UUID) async {
        guard !isWorking, let old = receipts.first(where: { $0.id == id }) else { return }
        progress = .checking
        defer { progress = nil }
        let new = await receipt(from: old.scans, replacing: old, isSurelyOne: true)
        if let index = receipts.firstIndex(where: { $0.id == id }) { receipts[index] = new }
    }

    /// Your word on what it's in. What was typed stays, unless the new currency has other decimals.
    func setCurrency(_ code: String, of id: UUID) async {
        guard !isWorking, let index = receipts.firstIndex(where: { $0.id == id }), receipts[index].cost.currencyCode != code else { return }
        let digits = receipts[index].formatter.exponent
        receipts[index].currencyIsYours = true
        receipts[index].cost.setCurrency(code, rate: rate(from: code), bill: nil)
        if receipts[index].formatter.exponent == digits {
            receipts[index].cost.setBill(receipts[index].total)
        } else {
            progress = .checking
            defer { progress = nil }
            let old = receipts[index]
            let new = await receipt(from: old.scans, replacing: old, isSurelyOne: old.isOneAnyway)
            if let index = receipts.firstIndex(where: { $0.id == id }) { receipts[index] = new }
        }
    }

    /// Worth offering first when picking a currency.
    func likelyCurrencies(for receipt: Receipt) -> [String] {
        let printed = ReceiptParser.currency(in: receipt.text.components(separatedBy: "\n"))
        return ([formatter.currencyCode] + [printed].compactMap { $0 } + service.otherCurrencies(in: hangout)).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    /// From another receipt of this go, or an expense that's already in the hangout.
    private func rate(from code: String) -> ExchangeRate? {
        receipts.last { $0.cost.currencyCode == code && $0.cost.exchangeRate != nil }?.cost.exchangeRate ?? service.lastRate(from: code, in: hangout)
    }

    /// One receipt from its photos. The best reading wins: the photos together, one of them alone, or the model's.
    private func receipt(from pages: [Page], replacing old: Receipt? = nil, isSurelyOne: Bool = false) async -> Receipt {
        var cost = old?.cost ?? BillCost(home: formatter)
        if old?.currencyIsYours != true, let printed = ReceiptParser.currency(in: pages.flatMap { $0.rows.map(\.text) }) {
            cost.setCurrency(printed, rate: rate(from: printed), bill: nil)
        }
        let formatter = cost.formatter, parser = ReceiptParser(exponent: formatter.exponent)
        let joined = ReceiptStitcher.join(pages.map(\.rows), parser: parser)
        var rows = joined.rows, scan = parser.parse(rows: rows.map(\.text))
        let looksSeparate = joined.groups.count > 1 && !isSurelyOne
        // One good photo beats a mix with poor ones, but only when they show the same receipt.
        if !scan.addsUp && pages.count > 1 && joined.groups.count == 1 {
            for page in pages {
                let alone = parser.parse(rows: page.rows.map(\.text))
                if alone.addsUp { (rows, scan) = (page.rows, alone) }
            }
        }
        let text = joined.rows.map(\.text).joined(separator: "\n")
        if !scan.addsUp, let reading = await helper.read(rows.map(\.text).joined(separator: "\n")),
           let better = ReceiptChecker.verified(reading, rows: rows, parsed: scan, parser: parser) {
            scan = better
        }

        // Where two photos overlap, a line can still come in twice. When it's exactly what's too much, it did.
        if pages.count > 1, scan.missing.isNegative,
           let twice = scan.items.indices.dropFirst().first(where: { index in
               scan.items[index].amount == -scan.missing && scan.items[..<index].contains {
                   $0.amount == scan.items[index].amount && ReceiptChecker.likeness($0.title, scan.items[index].title) >= 0.7
               }
           }) { scan.items.remove(at: twice) }

        let shop = scan.merchant.map(Self.tidied) ?? ""
        let shopRow = scan.merchant.flatMap { name in rows.first { $0.text.contains(name) } }
        let read = scan.items.map { Self.tidied($0.title) }
        // The shop's name goes first, so it's spelled right too.
        let answers = await helper.spell([shop] + read)?.map { (text: Self.tidied($0.text), isSure: $0.isSure) }
        let guesses = answers.map { Array($0.dropFirst()) }
        let items = scan.items.enumerated().map { index, item -> Item in
            let row = item.row.flatMap { rows.indices.contains($0) ? rows[$0] : nil }
            var (name, doubt) = ReceiptChecker.name(read[index], guess: guesses?[index])
            // Once the items add up, every price is right. Until then, the shakiest ones are worth a look.
            if !scan.addsUp, let row, row.isDisputed || row.confidence < 0.5 { doubt = .price }
            let amountText = formatter.editingString(item.amount)
            let known = old?.items.first { $0.amountText == amountText && ReceiptChecker.likeness($0.title, name) >= 0.7 }
            // A second photo doesn't undo what you've already said.
            if let known, known.doubt == nil { (name, doubt) = (known.title, nil) }
            return Item(title: name, amountText: amountText, members: known?.members ?? [], doubt: doubt, strip: row?.strip)
        }
        var (title, titleDoubt) = ReceiptChecker.name(shop, guess: answers?.first)
        // The name you already checked or typed stays.
        if let old, shop.isEmpty || old.titleDoubt == nil && ReceiptChecker.likeness(old.title, title) >= 0.7 { (title, titleDoubt) = (old.title, old.titleDoubt) }
        let totalText = scan.hasPrintedSum || old == nil ? scan.total.map(formatter.editingString) ?? "" : old?.totalText ?? ""
        cost.setBill(formatter.money(from: totalText).flatMap { $0.isPositive ? $0 : nil })
        return Receipt(
            id: old?.id ?? UUID(), scans: pages, text: text,
            title: title, titleDoubt: title.isEmpty ? nil : titleDoubt, titleStrip: shopRow?.strip,
            namesChecked: answers != nil,
            totalText: totalText, cost: cost, currencyIsYours: old?.currencyIsYours ?? false,
            items: items, payerID: old?.payerID ?? (members.first(where: \.isMe) ?? members.first)?.id ?? UUID(),
            printedItems: scan.items.isEmpty ? nil : scan.itemsTotal + scan.missing,
            hasPrintedSum: scan.hasPrintedSum,
            separate: looksSeparate ? joined.groups : [],
            isOneAnyway: joined.groups.count > 1 && isSurelyOne
        )
    }

    /// Receipts shout: "GREEN GARDEN" → "Green Garden".
    private static func tidied(_ text: String) -> String {
        text == text.uppercased() ? text.capitalized : text
    }

    nonisolated static let readPhoto: Reader = { data, exponent in
        guard let image = ReceiptReader.image(from: data) else { throw ServiceError.notAPhoto }
        let page = try await ReceiptReader.page(in: image, exponent: exponent)
        guard let photo = PhotoData.receipt(from: page.picture) else { throw ServiceError.notAPhoto }
        return Page(photo: photo, rows: ReceiptParser.receiptRows(page.lines) { ReceiptReader.strip(of: page.picture, at: $0) })
    }

    // MARK: Asking

    /// What the app isn't sure about, most important first. Empty means it's confident.
    func questions(for receipt: Receipt) -> [Question] {
        var questions: [Question] = receipt.total == nil ? [.total] : []
        questions += receipt.items.filter { $0.doubt != nil || receipt.price(of: $0) == nil }.map { .item($0.id) }
        if let gap = gap(in: receipt), !receipt.acceptsGap { questions.append(.gap(gap)) }
        // Last: it changes nothing about the money.
        if receipt.titleDoubt != nil { questions.append(.shop) }
        return questions
    }

    /// The items add up to what's printed and no name looked wrong. That proves the prices, never the names.
    func isConfident(about receipt: Receipt) -> Bool {
        receipt.separate.isEmpty && !receipt.isOneAnyway && receipt.namesChecked && questions(for: receipt).isEmpty && !receipt.items.isEmpty && receipt.hasPrintedSum && gap(in: receipt) == nil
    }

    /// How far the items are from what's printed. Nil when they match, or nothing was printed to compare with.
    func gap(in receipt: Receipt) -> Money? {
        guard let printed = receipt.printedItems else { return nil }
        let gap = printed - receipt.items.compactMap(receipt.price).sum()
        return gap.isZero ? nil : gap
    }

    // MARK: Sums

    /// All receipts together in the hangout's currency, or nil while one has no total or no rate.
    var combinedTotal: Money? {
        let totals = receipts.map(\.cost.cost)
        return totals.contains(nil) ? nil : totals.compactMap { $0 }.sum()
    }

    /// One line about what's left to check, for the list. It can still be saved: the total is what counts.
    func warning(for receipt: Receipt) -> String? {
        let questions = questions(for: receipt)
        if receipt.total != nil && receipt.cost.cost == nil { return String(localized: "What was it in \(formatter.currencyCode)?") }
        switch questions.count {
        case 0: return nil
        case 1:
            switch questions[0] {
            case .total: return String(localized: "Enter the total")
            case .item, .shop: return String(localized: "1 thing to check")
            case .gap(let gap): return Self.gapText(gap, receipt.formatter)
            }
        default: return String(localized: "\(questions.count) things to check")
        }
    }

    static func gapText(_ gap: Money, _ formatter: MoneyFormatter) -> String {
        gap.isPositive ? String(localized: "\(formatter.string(gap)) of items couldn't be read")
                       : String(localized: "Items add up to \(formatter.string(-gap)) too much")
    }

    /// "Everyone", "Maya", "Maya, Leo".
    func who(had item: Item) -> String {
        let names = members.filter { item.members.contains($0.id) }.map(\.displayName)
        return names.isEmpty ? String(localized: "Everyone") : names.joined(separator: ", ")
    }

    func draft(for receipt: Receipt) -> ExpenseDraft? {
        guard let total = receipt.cost.cost else { return nil }
        let order = members.map(\.id)
        let items = receipt.items.compactMap { item -> ItemDraft? in
            guard let amount = receipt.price(of: item) else { return nil }
            let name = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
            return ItemDraft(title: name.isEmpty ? String(localized: "Item") : name, amount: amount,
                             memberIDs: order.filter(item.members.contains))
        }
        let title = receipt.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return ExpenseDraft(id: receipt.id, title: title.isEmpty ? String(localized: "Receipt") : title, total: total, bill: receipt.cost.foreignBill,
                            payerID: receipt.payerID, participantIDs: Set(order), items: items, itemsDecide: true)
    }

    // MARK: Saving

    /// Not while it isn't clear how many receipts there are: one of them would be lost.
    var canSave: Bool { !isWorking && receipts.allSatisfy(\.separate.isEmpty) && combinedTotal != nil && !receipts.isEmpty }

    /// Saved ones leave the list, so trying again after a problem adds nothing twice.
    func save() throws {
        while let receipt = receipts.first {
            guard let draft = draft(for: receipt) else { throw ServiceError.invalidAmount }
            try service.save(draft, text: receipt.text, photo: PhotoData.stacked(receipt.pages), in: hangout)
            receipts.removeFirst()
        }
    }
}
