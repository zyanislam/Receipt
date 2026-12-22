import SwiftData
import SwiftUI

/// One friend: what's between you, and every hangout with them.
struct PersonDetailView: View {
    let person: Person

    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    /// Recalculate when any hangout changes.
    @Query private var hangouts: [Hangout]

    @State private var renaming = false
    @State private var name = ""
    @State private var error: Error?

    var body: some View {
        let ledger = services.ledger.ledger().person(person.id)

        List {
            Section {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    PersonLabel(person: person, showsAvatar: true)
                    Text(BalanceText.withMe(ledger.withMe) ?? String(localized: "You're square"))
                        .font(Theme.Font.title)
                        .foregroundStyle(Self.tone(ledger.withMe))
                    if let others = othersText(ledger) {
                        Text(others)
                            .font(Theme.Font.caption)
                            .foregroundStyle(Theme.Color.textSecondary)
                    }
                }
                .padding(.vertical, Theme.Space.xs)
                .accessibilityElement(children: .combine)
                .receiptRow()
            }

            Section {
                if ledger.entries.isEmpty {
                    Text("No hangouts with \(person.displayName) yet.")
                        .foregroundStyle(Theme.Color.textSecondary)
                        .receiptRow(rule: false)
                }
                ForEach(ledger.entries) { entry in
                    NavigationLink {
                        HangoutDetailView(hangout: entry.hangout)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.hangout.title).font(Theme.Font.headline)
                            Text(entryDetail(entry))
                                .font(Theme.Font.caption)
                                .foregroundStyle(entry.hasError ? Theme.Color.negative : Theme.Color.textSecondary)
                        }
                    }
                    .receiptRow()
                }
            } header: {
                Text("Hangouts").receiptHeader()
            }

            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                HStack(spacing: Theme.Space.s) {
                    Button("Rename", systemImage: "pencil") {
                        name = person.name
                        renaming = true
                    }
                    if person.isArchived {
                        Button("Restore", systemImage: "arrow.uturn.backward") { run { try services.people.restore(person) } }
                    } else {
                        Button("Archive", systemImage: "archivebox") {
                            run { try services.people.archive(person) }
                            dismiss()
                        }
                    }
                }
                .buttonStyle(.receiptChip())
                Text("Archived people stay in past hangouts but aren't offered for new ones.").receiptFooter()
            }
            .receiptRow(rule: false)
        }
        .receiptList()
        .navigationTitle(person.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .alert("Rename", isPresented: $renaming) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save") { run { try services.people.rename(person, to: name) } }
        }
        .errorAlert($error)
    }

    static func tone(_ amounts: Amounts) -> Color {
        let theyOwe = !amounts.positive.isZero
        let iOwe = !amounts.negated.positive.isZero
        if theyOwe && !iOwe { return Theme.Color.positive }
        if iOwe && !theyOwe { return Theme.Color.negative }
        return Theme.Color.textSecondary
    }

    private func othersText(_ ledger: PersonLedger) -> String? {
        let owesAnyone = ledger.owesAnyone
        guard !owesAnyone.isZero, owesAnyone != ledger.withMe.positive else { return nil }
        return String(localized: "Still owes \(owesAnyone.formatted()) in total, including to others.")
    }

    private func entryDetail(_ entry: LedgerEntry) -> String {
        let date = entry.hangout.date.formatted(date: .abbreviated, time: .omitted)
        if entry.hasError { return String(localized: "\(date) · Needs attention") }
        let balance = BalanceText.withMe(Amounts(entry.withMe, currency: entry.currency))
        return [date, balance ?? String(localized: "Square")].joined(separator: " · ")
    }

    private func run(_ action: () throws -> Void) {
        do { try action() } catch { self.error = error }
    }
}
