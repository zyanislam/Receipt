import SwiftUI

/// The home page before the first hangout: the same slip and cards as the full one, saying what goes where.
struct WelcomeView: View {
    let start: () -> Void
    let showSample: () -> Void

    var body: some View {
        List {
            TornSlip {
                Text("Nothing to split yet")
                    .font(Theme.Font.title)
                Text("What you're owed and what you owe will show here.")
                    .font(Theme.Font.body)
                    .foregroundStyle(Theme.Color.slipSecondary)
            }
            .receiptRow(rule: false)

            Button(action: start) {
                card("plus", 0, "Your first hangout", "Dinner, a trip, a movie. It takes a minute.", isPlaceholder: true)
            }
            .buttonStyle(.plain)
            .receiptRow(rule: false, vertical: Theme.Space.xs + 2)

            Section {
                card("person.2.fill", 1, "Pick who came", "Friends don't need the app.")
                    .receiptRow(rule: false, vertical: Theme.Space.xs + 2)
                card("cart.fill", 3, "Add what was bought", "Equal, fixed, or someone covering someone.")
                    .receiptRow(rule: false, vertical: Theme.Space.xs + 2)
                card("checkmark", 2, "Tick off who paid", "Send a receipt, or remind them.")
                    .receiptRow(rule: false, vertical: Theme.Space.xs + 2)
            } header: {
                HStack {
                    Text("How it works").receiptHeader()
                    Spacer()
                    Button("See a sample", action: showSample)
                        .font(Theme.Font.callout)
                        .textCase(nil)
                        .foregroundStyle(Theme.Color.accent)
                        .frame(minHeight: Theme.Size.tapTarget)
                        .contentShape(Rectangle())
                }
            }
        }
        .receiptList(paper: Theme.Color.surface)
        .navigationTitle("Hangouts")
        .safeAreaInset(edge: .bottom) {
            ReceiptActionBar(background: Theme.Color.surface) {
                Button("Start a hangout", systemImage: "plus", action: start)
                    .buttonStyle(.receipt)
            }
        }
    }

    /// Shaped like a hangout's card. A placeholder is only an outline, waiting to be filled.
    private func card(_ symbol: String, _ tint: Int, _ title: LocalizedStringKey, _ detail: LocalizedStringKey,
                      isPlaceholder: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.card)
        return HStack(spacing: Theme.Space.s + 4) {
            Image(systemName: symbol)
                .font(Theme.Font.checkBox)
                .foregroundStyle(Theme.Color.onTint)
                .frame(width: Theme.Size.tile, height: Theme.Size.tile)
                .background(Theme.Color.tint(tint), in: RoundedRectangle(cornerRadius: Theme.Radius.tile))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Theme.Font.headline).foregroundStyle(Theme.Color.textPrimary)
                Text(detail).font(Theme.Font.footnote).foregroundStyle(Theme.Color.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(Theme.Space.m)
        .background { if !isPlaceholder { shape.fill(Theme.Color.card) } }
        .overlay {
            if isPlaceholder {
                shape.strokeBorder(Theme.Color.leader, style: StrokeStyle(lineWidth: Theme.Stroke.button, dash: Theme.Stroke.dash))
            }
        }
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack { WelcomeView(start: {}, showSample: {}) }
}
