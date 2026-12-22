import SwiftUI
import UIKit

/// The hangout as a printed receipt, for sending to the group as a picture.
/// Always drawn in light ink at the default text size, so it looks the same wherever it's sent.
struct ShareCardView: View {
    let card: ShareCard

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack(spacing: Theme.Space.s) {
                KittyMark(size: Theme.Size.navMark)
                ReceiptCaption("Receipt", color: Theme.Color.textPrimary)
            }

            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(card.title)
                    .font(Theme.Font.title)
                    .foregroundStyle(Theme.Color.textPrimary)
                ReceiptCaption(card.subtitle)
            }

            DashedRule()

            section("Items") {
                ForEach(card.items) { item in
                    LeaderRow {
                        Text("\(Text(item.label)) \(Text(item.note.map { "(\($0))" } ?? "").foregroundStyle(Theme.Color.textSecondary))")
                            .font(Theme.Font.body)
                            .foregroundStyle(Theme.Color.textPrimary)
                    } value: {
                        amount(item.amount)
                    }
                }
            }

            VStack(spacing: Theme.Space.s + 2) {
                DoubleRule()
                LeaderRow {
                    ReceiptCaption("Total", color: Theme.Color.textPrimary)
                } value: {
                    Text(card.total)
                        .font(Theme.Font.amountLarge)
                        .foregroundStyle(Theme.Color.textPrimary)
                }
            }

            if let problem = card.problem {
                DashedRule()
                Text(problem)
                    .font(Theme.Font.body)
                    .foregroundStyle(Theme.Color.negative)
            } else {
                DashedRule()
                section("Shares") {
                    ForEach(card.shares) { share in
                        VStack(alignment: .leading, spacing: 2) {
                            LeaderRow {
                                Text(share.label)
                                    .font(Theme.Font.headline)
                                    .foregroundStyle(Theme.Color.textPrimary)
                            } value: {
                                amount(share.amount)
                            }
                            if let note = share.note { ReceiptCaption(note) }
                        }
                    }
                }

                DashedRule()
                if card.isSettled {
                    ReceiptCaption("Everyone's square ✓", color: Theme.Color.accent)
                } else {
                    section("To pay") {
                        ForEach(card.transfers) { transfer in
                            LeaderRow {
                                Text(transfer.label)
                                    .font(Theme.Font.headline)
                                    .foregroundStyle(Theme.Color.textPrimary)
                            } value: {
                                amount(transfer.amount)
                            }
                        }
                    }
                }
            }

            if let instructions = card.instructions {
                DashedRule()
                Text(instructions)
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Color.textSecondary)
            }

            ReceiptCaption("* Thank you *")
                .frame(maxWidth: .infinity)
                .padding(.top, Theme.Space.s)
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.l + Theme.Size.tornEdge)
        .frame(width: Theme.Size.shareCardWidth)
        .background(Theme.Color.background, in: TornPaper())
        .padding(Theme.Space.l)
        .background(Theme.Color.surface)
    }

    private func section<Content: View>(_ title: LocalizedStringKey,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text(title).receiptHeader()
            content()
        }
    }

    private func amount(_ text: String) -> some View {
        Text(text)
            .font(Theme.Font.amount)
            .foregroundStyle(Theme.Color.textPrimary)
    }

    /// The card as a PNG at 3× scale, in light mode at the default text size.
    @MainActor
    static func render(_ card: ShareCard) -> UIImage? {
        let renderer = ImageRenderer(content: ShareCardView(card: card)
            .environment(\.colorScheme, .light)
            .dynamicTypeSize(.large))
        renderer.scale = 3
        return renderer.uiImage
    }
}

/// Shows the receipt image as it will be sent, with a button to share it.
struct ShareImageSheet: View {
    let hangout: Hangout

    @Environment(\.dismiss) private var dismiss
    @Environment(AppServices.self) private var services
    @State private var image: UIImage?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .accessibilityLabel(Text("Receipt for \(hangout.title)"))
                        .padding(Theme.Space.m)
                } else {
                    ProgressView()
                        .padding(Theme.Space.xl)
                }
            }
            .background(Theme.Color.surface)
            .navigationTitle("Share as image")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let image, let data = image.pngData() {
                    ReceiptActionBar(background: Theme.Color.surface) {
                        ShareLink(
                            item: ExportFile(name: card.fileName, data: data, type: .png),
                            preview: SharePreview(card.title, image: Image(uiImage: image))
                        ) {
                            Text("Share image ↗")
                        }
                        .buttonStyle(.receipt)
                    }
                }
            }
            .task { image = ShareCardView.render(card) }
        }
    }

    private var card: ShareCard {
        ShareCard(hangout: hangout, calculation: services.hangouts.calculate(hangout),
                  instructions: services.settings.paymentInstructions)
    }
}

#Preview {
    let (services, container) = AppServices.preview { people, hangouts in
        let me = try people.ensureMe()
        let ana = try people.add(name: "Ana")
        let rafi = try people.add(name: "Rafi")
        let hangout = try hangouts.create(title: "Dinner", date: .now, people: [me, ana, rafi])
        try hangouts.save(ExpenseDraft(id: UUID(), title: "Dinner", total: .init(minor: 120_000), payerID: me.id,
                                       participantIDs: Set(hangout.memberIDs)), in: hangout)
    }
    let hangout = try! container.mainContext.fetch(.init(predicate: nil as Predicate<Hangout>?)).first!
    ShareCardView(card: ShareCard(hangout: hangout, calculation: services.hangouts.calculate(hangout),
                                  instructions: "Cash or bank transfer, thanks"))
        .environment(services)
        .modelContainer(container)
}
