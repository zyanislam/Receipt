import SwiftUI

/// The home page before the first hangout: the same slip and button as the full one, and room for the first card.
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

            Button(action: start) { placeholder }
                .buttonStyle(.plain)
                .receiptRow(rule: false, vertical: Theme.Space.xs + 2)

            Button("See a sample first", action: showSample)
                .font(Theme.Font.callout)
                .foregroundStyle(Theme.Color.accent)
                .frame(maxWidth: .infinity, minHeight: Theme.Size.tapTarget)
                .contentShape(Rectangle())
                .buttonStyle(.plain)
                .receiptRow(rule: false, vertical: Theme.Space.xs)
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

    /// The outline of a hangout's card, waiting to be filled.
    private var placeholder: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.card)
        return HStack(spacing: Theme.Space.s + 4) {
            Image(systemName: "plus")
                .font(Theme.Font.checkBox)
                .foregroundStyle(Theme.Color.textPrimary)
                .frame(width: Theme.Size.tile, height: Theme.Size.tile)
                .background(Theme.Color.quiet, in: RoundedRectangle(cornerRadius: Theme.Radius.tile))
            VStack(alignment: .leading, spacing: 3) {
                Text("Your first hangout").font(Theme.Font.headline).foregroundStyle(Theme.Color.textPrimary)
                Text("Pick who came, add what was bought.").font(Theme.Font.footnote).foregroundStyle(Theme.Color.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(Theme.Space.m)
        .overlay {
            shape.strokeBorder(Theme.Color.leader, style: StrokeStyle(lineWidth: Theme.Stroke.button, dash: Theme.Stroke.dash))
        }
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack { WelcomeView(start: {}, showSample: {}) }
}
