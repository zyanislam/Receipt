import Foundation
import SplitKit
import SwiftData

/// A full copy of your data, as JSON. Amounts are in minor units of each hangout's currency.
struct ExportArchive: Codable, Equatable {
    struct PersonRecord: Codable, Equatable {
        var id: UUID
        var name: String
        var emoji: String?
        /// Since version 2.
        var email: String?
        /// Since version 3. A small JPEG.
        var photo: Data?
        var isMe: Bool
        var isArchived: Bool
    }

    struct GroupRecord: Codable, Equatable {
        var id: UUID
        var name: String
        var memberIDs: [UUID]
    }

    struct RuleRecordExport: Codable, Equatable {
        var kind: String
        var memberID: UUID
        var amountMinor: Int64?
        var title: String?
        var weightHundredths: Int?
        var covererID: UUID?
        var trackIOU: Bool
    }

    struct Item: Codable, Equatable {
        var title: String
        var amountMinor: Int64
        /// Since version 7. Who had it; empty means everyone.
        var memberIDs: [UUID]?
    }

    struct CoPayer: Codable, Equatable {
        var id: UUID
        var amountMinor: Int64
    }

    struct ExpenseRecord: Codable, Equatable {
        var id: UUID
        var title: String
        var totalMinor: Int64
        var subtotalMinor: Int64?
        var taxBasisPoints: Int?
        var tipBasisPoints: Int?
        var payerID: UUID
        /// Since version 5. What others put in, as id and amount; `payerID` paid the rest.
        var coPayers: [CoPayer]?
        /// Empty means everyone.
        var participantIDs: [UUID]
        var rules: [RuleRecordExport]
        /// Since version 6. What was on the receipt, in order.
        var items: [Item]?
        /// Since version 7. Whether who had what decides the shares.
        var itemsDecide: Bool?
        /// Since version 8. The printed total, when it was in another currency; items and subtotal are in it too.
        var billCurrencyCode: String?
        var billTotalMinor: Int64?
    }

    struct PaymentRecord: Codable, Equatable {
        var id: UUID
        var fromID: UUID
        var toID: UUID
        var amountMinor: Int64
        var kind: String
        var method: String?
        var note: String?
        var paidAt: Date
    }

    struct ScannedReceiptRecord: Codable, Equatable {
        var id: UUID
        var merchant: String
        var text: String
        var totalMinor: Int64
        var scannedAt: Date
        var expenseID: UUID?
        var photo: Data?
    }

    struct HangoutRecord: Codable, Equatable {
        var id: UUID
        var title: String
        var date: Date
        var currencyCode: String
        var roundingUnitMinor: Int64
        var settlementStyle: String
        var note: String?
        var isArchived: Bool
        var memberIDs: [UUID]
        var rules: [RuleRecordExport]
        var expenses: [ExpenseRecord]
        var payments: [PaymentRecord]
        /// Since version 4.
        var receipts: [ScannedReceiptRecord]?
    }

    /// 2 added people's emails, 3 their photos, 4 scanned receipts, 5 several payers, 6 receipt items, 7 who had them, 8 bills in
    /// another currency. ImportService reads every version up to this one.
    static let currentVersion = 8

    var version = currentVersion
    var exportedAt: Date
    var people: [PersonRecord]
    var groups: [GroupRecord]
    var hangouts: [HangoutRecord]
}

@MainActor
final class ExportService {
    private let context: ModelContext
    private let hangouts: HangoutService

    init(context: ModelContext, hangouts: HangoutService) {
        self.context = context
        self.hangouts = hangouts
    }

    func archive(now: Date = .now) throws -> ExportArchive {
        // Sorted by content, not by when things were created, so a restored backup exports identically.
        let people = try context.fetch(FetchDescriptor<Person>()).sorted {
            ($0.isMe ? 0 : 1, $0.name, $0.id.uuidString) < ($1.isMe ? 0 : 1, $1.name, $1.id.uuidString)
        }
        let groups = try context.fetch(FetchDescriptor<FriendGroup>()).sorted {
            ($0.name, $0.id.uuidString) < ($1.name, $1.id.uuidString)
        }
        let hangouts = try context.fetch(FetchDescriptor<Hangout>()).sorted {
            ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString)
        }

        return ExportArchive(
            exportedAt: now,
            people: people.map {
                .init(id: $0.id, name: $0.name, emoji: $0.emoji, email: $0.email, photo: $0.photo, isMe: $0.isMe, isArchived: $0.isArchived)
            },
            groups: groups.map { group in
                .init(id: group.id, name: group.name,
                      memberIDs: (group.memberships ?? []).sorted { $0.sortIndex < $1.sortIndex }.compactMap { $0.person?.id })
            },
            hangouts: hangouts.map { hangout in
                .init(
                    id: hangout.id, title: hangout.title, date: hangout.date, currencyCode: hangout.currencyCode,
                    roundingUnitMinor: hangout.roundingUnitMinor, settlementStyle: hangout.settlementStyle,
                    note: hangout.note, isArchived: hangout.isArchived, memberIDs: hangout.memberIDs,
                    rules: Self.rules(hangout.rules ?? []),
                    expenses: hangout.orderedExpenses.map { expense in
                        .init(id: expense.id, title: expense.title, totalMinor: expense.totalMinor,
                              subtotalMinor: expense.subtotalMinor, taxBasisPoints: expense.taxBasisPoints,
                              tipBasisPoints: expense.tipBasisPoints, payerID: expense.payerID,
                              coPayers: zip(expense.coPayerIDs, expense.coPayerAmounts).map { .init(id: $0, amountMinor: $1) },
                              participantIDs: expense.participantIDs, rules: Self.rules(expense.rules ?? []),
                              items: expense.orderedItems.map { .init(title: $0.title, amountMinor: $0.amountMinor, memberIDs: $0.memberIDs) },
                              itemsDecide: expense.itemsDecide,
                              billCurrencyCode: expense.billCurrencyCode, billTotalMinor: expense.billTotalMinor)
                    },
                    payments: (hangout.payments ?? []).sorted { $0.paidAt < $1.paidAt }.map { payment in
                        .init(id: payment.id, fromID: payment.fromID, toID: payment.toID, amountMinor: payment.amountMinor,
                              kind: payment.kindRaw, method: payment.method, note: payment.note, paidAt: payment.paidAt)
                    },
                    receipts: (hangout.receipts ?? []).sorted { ($0.scannedAt, $0.id.uuidString) < ($1.scannedAt, $1.id.uuidString) }.map {
                        .init(id: $0.id, merchant: $0.merchant, text: $0.text, totalMinor: $0.totalMinor,
                              scannedAt: $0.scannedAt, expenseID: $0.expenseID, photo: $0.photo)
                    }
                )
            }
        )
    }

    func json(now: Date = .now) throws -> Data {
        try Self.encoder().encode(archive(now: now))
    }

    /// Writes dates as ISO 8601 rounded to the millisecond, e.g. 2026-12-21T20:00:00.123Z.
    nonisolated static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(dateString(date))
        }
        return encoder
    }

    /// Reads a JSON export back.
    nonisolated static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            guard let date = date(from: text) else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not a date: \(text)"))
            }
            return date
        }
        return decoder
    }

    /// Rounding to whole milliseconds first means writing a date that was read back gives the same text,
    /// even though dates are stored as floating-point seconds.
    nonisolated static func dateString(_ date: Date) -> String {
        let milliseconds = Int64((date.timeIntervalSince1970 * 1000).rounded())
        let seconds = milliseconds.quotientAndRemainder(dividingBy: 1000)
        let (whole, fraction) = seconds.remainder < 0 ? (seconds.quotient - 1, seconds.remainder + 1000) : seconds
        let base = Date(timeIntervalSince1970: TimeInterval(whole)).formatted(Date.ISO8601FormatStyle())
        return base.dropLast() + "." + String(format: "%03lld", fraction) + "Z"
    }

    nonisolated static func date(from text: String) -> Date? {
        if let date = try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
            let milliseconds = (date.timeIntervalSince1970 * 1000).rounded()
            return Date(timeIntervalSince1970: milliseconds / 1000)
        }
        return try? Date(text, strategy: Date.ISO8601FormatStyle())
    }

    /// One row per person per hangout, for spreadsheets. Amounts are plain numbers in the hangout's currency.
    func csv() throws -> String {
        let all = try context.fetch(FetchDescriptor<Hangout>(sortBy: [SortDescriptor(\.date)]))
        var rows = [["Hangout", "Date", "Currency", "Person", "Share", "Paid for expenses", "Balance", "Status"]]
        let dateFormat = Date.ISO8601FormatStyle().year().month().day()

        for hangout in all {
            let exponent = MoneyFormatter(currencyCode: hangout.currencyCode).exponent
            func number(_ money: Money?) -> String { (money ?? .zero).decimal(exponent: exponent).description }
            let result = try? hangouts.calculate(hangout).get()
            for person in hangout.orderedPeople {
                let member = MemberID(person.id)
                let status: String = if let result {
                    result.isSettled(member) ? "square" : ((result.net[member] ?? .zero).isPositive ? "gets back" : "owes")
                } else {
                    "needs attention"
                }
                rows.append([
                    hangout.title, hangout.date.formatted(dateFormat), hangout.currencyCode, person.name,
                    number(result?.responsibility[member]), number(result?.paid[member]), number(result?.net[member]), status,
                ])
            }
        }
        return rows.map { $0.map(Self.escape).joined(separator: ",") }.joined(separator: "\n") + "\n"
    }

    private static func escape(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func rules(_ records: [RuleRecord]) -> [ExportArchive.RuleRecordExport] {
        records
            .sorted { ($0.memberID.uuidString, $0.kindRaw, $0.id.uuidString) < ($1.memberID.uuidString, $1.kindRaw, $1.id.uuidString) }
            .map { .init(kind: $0.kindRaw, memberID: $0.memberID, amountMinor: $0.amountMinor, title: $0.title,
                         weightHundredths: $0.weightHundredths, covererID: $0.covererID, trackIOU: $0.trackIOU) }
    }
}
