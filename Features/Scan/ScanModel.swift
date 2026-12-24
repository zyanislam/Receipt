import Foundation
import Observation
import SplitKit

/// Receipts being scanned into a hangout: what was read, who had what, and what they add up to.
/// Nothing is saved until every receipt has been looked at.
@MainActor
@Observable
final class ScanModel {
    struct Item: Identifiable, Equatable {
        var id = UUID()
        var title: String
        var amountText: String
        /// Who had it. Empty = everyone.
        var members: Set<UUID> = []
    }

    struct Receipt: Identifiable, Equatable {
        var id = UUID()
        /// Photos as JPEGs, in order. More than one for a long receipt.
        var pages: [Data]
        var lines: [TextLine]
        var title: String
        var totalText: String
        var items: [Item]
        var payerID: UUID
        /// What the receipt says its items add up to.
        var printedItems: Money?

        var text: String { ReceiptParser.rows(lines).joined(separator: "\n") }
    }

    /// Also gets the currency's decimal digits.
    typealias Reader = @Sendable (Data, Int) async throws -> (photo: Data, lines: [TextLine])

    let hangout: Hangout
    let formatter: MoneyFormatter
    var receipts: [Receipt] = []
    /// Photos still being read.
    private(set) var reading = 0

    private let service: ReceiptService
    private let read: Reader

    init(hangout: Hangout, service: ReceiptService, read: @escaping Reader = ScanModel.readPhoto) {
        self.hangout = hangout
        self.service = service
        self.read = read
        formatter = hangout.formatter
    }

    var members: [Person] { hangout.orderedPeople }

    // MARK: Adding

    /// Each photo is a receipt of its own. `joinPrevious` says otherwise.
    func add(_ photos: [Data]) async throws {
        reading += photos.count
        var unreadable = 0
        for photo in photos {
            do {
                let page = try await read(photo, formatter.exponent)
                receipts.append(receipt(pages: [page.photo], lines: page.lines))
            } catch {
                unreadable += 1
            }
            reading -= 1
        }
        if unreadable > 0 { throw ServiceError.notAPhoto }
    }

    /// This photo is more of the receipt before it. Both are read again as one; who had what starts over.
    func joinPrevious(_ id: UUID) {
        guard let index = receipts.firstIndex(where: { $0.id == id }), index > 0 else { return }
        let previous = receipts[index - 1], next = receipts[index]
        let bottom = previous.lines.map(\.box.maxY).max() ?? 0
        let moved = next.lines.map { TextLine(text: $0.text, box: $0.box.offsetBy(dx: 0, dy: bottom + 0.05)) }
        var joined = receipt(pages: previous.pages + next.pages, lines: previous.lines + moved)
        joined.payerID = previous.payerID
        receipts.replaceSubrange((index - 1)...index, with: [joined])
    }

    private func receipt(pages: [Data], lines: [TextLine]) -> Receipt {
        let scan = ReceiptParser(exponent: formatter.exponent).parse(lines)
        return Receipt(
            pages: pages, lines: lines,
            title: scan.merchant.map(Self.tidied) ?? "",
            totalText: scan.total.map(formatter.editingString) ?? "",
            items: scan.items.map { Item(title: Self.tidied($0.title), amountText: formatter.editingString($0.amount)) },
            payerID: (members.first(where: \.isMe) ?? members.first)?.id ?? UUID(),
            printedItems: scan.items.isEmpty ? nil : scan.itemsTotal + scan.missing
        )
    }

    /// Receipts shout: "GREEN GARDEN" → "Green Garden".
    private static func tidied(_ text: String) -> String {
        text == text.uppercased() ? text.capitalized : text
    }

    nonisolated static let readPhoto: Reader = { data, exponent in
        guard let image = ReceiptReader.image(from: data), let photo = PhotoData.receipt(from: image) else { throw ServiceError.notAPhoto }
        return (photo, try await ReceiptReader.lines(in: image, exponent: exponent))
    }

    // MARK: Sums

    func total(of receipt: Receipt) -> Money? {
        formatter.money(from: receipt.totalText).flatMap { $0.isPositive ? $0 : nil }
    }

    /// All receipts together, or nil while one has no total.
    var combinedTotal: Money? {
        let totals = receipts.map(total)
        return totals.contains(nil) ? nil : totals.compactMap { $0 }.sum()
    }

    /// Something to look at before saving. It can still be saved: the total is what counts.
    func warning(for receipt: Receipt) -> String? {
        if total(of: receipt) == nil { return String(localized: "Enter the total") }
        if receipt.items.contains(where: { formatter.money(from: $0.amountText)?.isPositive != true }) {
            return String(localized: "An item has no price")
        }
        guard let printed = receipt.printedItems else { return nil }
        let gap = printed - amount(of: receipt.items)
        if gap.isPositive { return String(localized: "\(formatter.string(gap)) of items couldn't be read") }
        if gap.isNegative { return String(localized: "Items add up to \(formatter.string(-gap)) too much") }
        return nil
    }

    private func amount(of items: [Item]) -> Money {
        items.compactMap { formatter.money(from: $0.amountText) }.sum()
    }

    /// "Everyone", "Maya", "Maya, Leo".
    func who(had item: Item) -> String {
        let names = members.filter { item.members.contains($0.id) }.map(\.displayName)
        return names.isEmpty ? String(localized: "Everyone") : names.joined(separator: ", ")
    }

    func draft(for receipt: Receipt) -> ExpenseDraft? {
        guard let total = total(of: receipt) else { return nil }
        let order = members.map(\.id)
        let items = receipt.items.map { item in
            ReceiptItem(title: item.title, amount: formatter.money(from: item.amountText) ?? .zero,
                        members: order.filter(item.members.contains).map(MemberID.init))
        }
        var rules: [UUID: MemberRules] = [:]
        for extra in ReceiptSplit.extras(items: items, total: total) {
            let title = extra.among > 1 ? "\(extra.title) ÷\(extra.among)" : extra.title
            rules[extra.member.rawValue, default: MemberRules()].extras.append(.init(title: title, amount: extra.amount))
        }
        let title = receipt.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return ExpenseDraft(id: receipt.id, title: title.isEmpty ? String(localized: "Receipt") : title, total: total,
                            payerID: receipt.payerID, participantIDs: Set(order), memberRules: rules,
                            items: items.filter(\.amount.isPositive).map { item in
                                let name = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
                                return ItemDraft(title: name.isEmpty ? String(localized: "Item") : name, amount: item.amount)
                            })
    }

    // MARK: Saving

    var canSave: Bool { reading == 0 && combinedTotal != nil && !receipts.isEmpty }

    /// Saved ones leave the list, so trying again after a problem adds nothing twice.
    func save() throws {
        while let receipt = receipts.first {
            guard let draft = draft(for: receipt) else { throw ServiceError.invalidAmount }
            try service.save(draft, text: receipt.text, photo: PhotoData.stacked(receipt.pages), in: hangout)
            receipts.removeFirst()
        }
    }
}
