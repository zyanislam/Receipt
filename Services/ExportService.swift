import Foundation
import SplitKit
import SwiftData

/// A full copy of your data, as JSON. Amounts are in minor units of each hangout's currency.
struct ExportArchive: Codable, Equatable {
    struct PersonRecord: Codable, Equatable {
        var id: UUID
        var name: String
        var emoji: String?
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

    struct ExpenseRecord: Codable, Equatable {
        var id: UUID
        var title: String
        var totalMinor: Int64
        var subtotalMinor: Int64?
        var taxBasisPoints: Int?
        var tipBasisPoints: Int?
        var payerID: UUID
        /// Empty means everyone.
        var participantIDs: [UUID]
        var rules: [RuleRecordExport]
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
    }

    var version = 1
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
        let people = try context.fetch(FetchDescriptor<Person>(sortBy: [SortDescriptor(\.createdAt)]))
        let groups = try context.fetch(FetchDescriptor<FriendGroup>(sortBy: [SortDescriptor(\.name)]))
        let hangouts = try context.fetch(FetchDescriptor<Hangout>(sortBy: [SortDescriptor(\.date)]))

        return ExportArchive(
            exportedAt: now,
            people: people.map {
                .init(id: $0.id, name: $0.name, emoji: $0.emoji, isMe: $0.isMe, isArchived: $0.isArchived)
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
                              participantIDs: expense.participantIDs, rules: Self.rules(expense.rules ?? []))
                    },
                    payments: (hangout.payments ?? []).sorted { $0.paidAt < $1.paidAt }.map { payment in
                        .init(id: payment.id, fromID: payment.fromID, toID: payment.toID, amountMinor: payment.amountMinor,
                              kind: payment.kindRaw, method: payment.method, note: payment.note, paidAt: payment.paidAt)
                    }
                )
            }
        )
    }

    func json(now: Date = .now) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.formatted(Self.dateFormat))
        }
        return try encoder.encode(archive(now: now))
    }

    /// Reads a JSON export back. Dates keep their fractions of a second.
    nonisolated static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            return try Date(text, strategy: dateFormat)
        }
        return decoder
    }

    nonisolated private static let dateFormat = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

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
