import Foundation
import SplitKit

/// Plain text for sharing to a group chat. Uses real names (your own name, not "You").
@MainActor
struct SummaryFormatter {
    let hangout: Hangout
    let instructions: String
    let locale: Locale

    init(hangout: Hangout, instructions: String, locale: Locale = .current) {
        self.hangout = hangout
        self.instructions = instructions.trimmingCharacters(in: .whitespacesAndNewlines)
        self.locale = locale
    }

    private var formatter: MoneyFormatter { MoneyFormatter(currencyCode: hangout.currencyCode, locale: locale) }
    private var text: RuleText { RuleText(hangout: hangout, locale: locale, usesRealNames: true) }
    private var date: String { hangout.date.formatted(.dateTime.day().month(.abbreviated).year().locale(locale)) }
    private func name(_ member: MemberID) -> String { text.name(member.rawValue) }

    /// The whole hangout: everyone's share and who still has to pay whom.
    func hangoutText(_ calculation: Result<HangoutResult, SplitError>) -> String {
        var lines = [
            "\(hangout.title) · \(date)",
            String(localized: "Total: \(formatter.string(Money(minor: hangout.totalMinor)))"),
        ]
        switch calculation {
        case .failure(let error):
            lines += ["", SplitErrorText.message(for: error, in: hangout)]
        case .success(let result):
            lines.append("")
            for person in hangout.orderedPeople {
                if let line = shareLine(person, result) { lines.append(line) }
            }
            lines.append("")
            if result.transfers.isEmpty {
                lines.append(String(localized: "Everyone's settled up."))
            } else {
                lines.append(String(localized: "Still to pay:"))
                for transfer in result.transfers {
                    lines.append("• \(name(transfer.from)) → \(name(transfer.to)): \(formatter.string(transfer.amount))")
                }
            }
        }
        if !instructions.isEmpty { lines += ["", instructions] }
        return lines.joined(separator: "\n")
    }

    /// A message for one person: what their share is made of, and whom to pay.
    func personText(_ person: Person, _ calculation: Result<HangoutResult, SplitError>) -> String {
        guard case .success(let result) = calculation else {
            return hangoutText(calculation)
        }
        let member = MemberID(person.id)
        let expenses = hangout.orderedExpenses
        let byExpense = Dictionary(uniqueKeysWithValues: expenses.map { (ExpenseID($0.id), $0.title) })
        var lines = [String(localized: "Hi \(person.name)! For \(hangout.title) (\(date)):")]

        for line in result.explanations[member] ?? [] {
            var label = text.line(line.kind, for: person.id)
            if expenses.count > 1, let expense = line.expense, let title = byExpense[expense] {
                label = "\(title): \(label)"
            }
            lines.append("• \(label): \(formatter.string(line.amount))")
        }
        lines.append(String(localized: "Your share: \(formatter.string(result.responsibility[member] ?? .zero))"))

        let toPay = result.transfers.filter { $0.from == member }
        let toGet = result.transfers.filter { $0.to == member }
        if !toPay.isEmpty {
            let parts = toPay.map { "\(name($0.to)) \(formatter.string($0.amount))" }
            lines.append(String(localized: "Please pay \(parts.formatted(.list(type: .and).locale(locale)))."))
        } else if !toGet.isEmpty {
            let parts = toGet.map { "\(name($0.from)) \(formatter.string($0.amount))" }
            lines.append(String(localized: "You'll get back: \(parts.formatted(.list(type: .and).locale(locale)))."))
        } else {
            lines.append(String(localized: "You're all settled up. Thanks!"))
        }
        if !instructions.isEmpty && !toPay.isEmpty { lines += ["", instructions] }
        return lines.joined(separator: "\n")
    }

    /// "Ana: $600.00 (incl. Cocktail $200.00)", "Sam: covered by Rafi", or nil for people with nothing to show.
    private func shareLine(_ person: Person, _ result: HangoutResult) -> String? {
        let member = MemberID(person.id)
        let lines = result.explanations[member] ?? []
        let owes = result.responsibility[member] ?? .zero

        if owes.isZero {
            let coverers = Set(lines.compactMap { line -> MemberID? in
                if case .coveredBy(let coverer) = line.kind { return coverer }
                return nil
            })
            guard !coverers.isEmpty else { return nil }
            let names = coverers.map(name).sorted().formatted(.list(type: .and).locale(locale))
            return String(localized: "\(person.name): covered by \(names)")
        }

        var details: [String] = []
        var extras: [String: Money] = [:]
        var covering: [MemberID: Money] = [:]
        for line in lines {
            switch line.kind {
            case .extra(let title): extras[title.isEmpty ? String(localized: "extras") : title, default: .zero] += line.amount
            case .covering(let other): covering[other, default: .zero] += line.amount
            default: break
            }
        }
        details += extras.keys.sorted().map { "\($0) \(formatter.string(extras[$0]!))" }
        details += hangout.orderedPeople.compactMap { other in
            covering[MemberID(other.id)].map { String(localized: "\(other.name)'s \(formatter.string($0))") }
        }
        let amount = formatter.string(owes)
        if details.isEmpty { return "\(person.name): \(amount)" }
        return String(localized: "\(person.name): \(amount) (incl. \(details.joined(separator: ", ")))")
    }
}
