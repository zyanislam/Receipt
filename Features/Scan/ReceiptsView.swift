import SplitKit
import SwiftData
import SwiftUI

/// Every receipt scanned for one hangout, or for all of them: the photo, and its words.
struct ReceiptsView: View {
    /// Nil shows every hangout's.
    let hangout: Hangout?

    @Query(sort: \ReceiptRecord.scannedAt, order: .reverse) private var all: [ReceiptRecord]
    @State private var query = ""

    var body: some View {
        let shown = all.filter { receipt in
            (hangout == nil || receipt.hangout?.id == hangout?.id)
                && (query.isEmpty || receipt.merchant.localizedStandardContains(query) || receipt.text.localizedStandardContains(query))
        }
        ScrollView {
            LazyVStack(spacing: Theme.Space.s + 4) {
                if shown.isEmpty {
                    if query.isEmpty {
                        ContentUnavailableView("No receipts yet", systemImage: "doc.text.image",
                                               description: Text("Open a hangout and tap Scan receipts."))
                    } else {
                        ContentUnavailableView.search(text: query)
                    }
                }
                ForEach(shown) { receipt in
                    NavigationLink { ReceiptRecordView(receipt: receipt) } label: { card(receipt) }
                        .buttonStyle(.plain)
                }
            }
            .padding(Theme.Space.m)
        }
        .background(Theme.Color.surface)
        .navigationTitle("Receipts")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "A place, or something you bought")
    }

    private func card(_ receipt: ReceiptRecord) -> some View {
        HStack(spacing: Theme.Space.s + 4) {
            ReceiptThumbnail(photo: receipt.photo)
            VStack(alignment: .leading, spacing: 3) {
                Text(receipt.merchant).font(Theme.Font.headline).foregroundStyle(Theme.Color.textPrimary).lineLimit(2)
                ReceiptCaption([receipt.scannedAt.formatted(.dateTime.day().month(.abbreviated)), hangout == nil ? receipt.hangout?.title : nil]
                    .compactMap { $0 }.joined(separator: " · "))
            }
            Spacer(minLength: 0)
            if let formatter = receipt.hangout?.formatter {
                AmountText(money: Money(minor: receipt.totalMinor), formatter: formatter)
            }
        }
        .padding(Theme.Space.m)
        .background(Theme.Color.card, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// One kept receipt. Its text can be selected and copied.
struct ReceiptRecordView: View {
    let receipt: ReceiptRecord

    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State private var showingPhoto = false
    @State private var confirmingDelete = false
    @State private var error: Error?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                if let photo = receipt.photo, let image = PhotoCache.image(photo) {
                    Button { showingPhoto = true } label: {
                        Image(uiImage: image).resizable().scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: Theme.Size.receiptPhoto)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Show the photo larger")
                }
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Text("Text").receiptHeader()
                    Text(receipt.text.isEmpty ? String(localized: "Nothing could be read.") : receipt.text)
                        .font(Theme.Font.caption)
                        .foregroundStyle(Theme.Color.textPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Theme.Space.m)
                        .background(Theme.Color.card, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
                }
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Button("Delete photo and text", systemImage: "trash") { confirmingDelete = true }
                        .buttonStyle(.receiptChip())
                    if services.receipts.expense(for: receipt) != nil {
                        Text("The expense stays in \(receipt.hangout?.title ?? "").").receiptFooter()
                    }
                }
            }
            .padding(Theme.Space.m)
        }
        .background(Theme.Color.surface)
        .navigationTitle(receipt.merchant)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingPhoto) { PhotoSheet(photos: [receipt.photo].compactMap { $0 }) }
        .confirmationDialog("Delete this receipt's photo and text?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                do {
                    try services.receipts.delete(receipt)
                    dismiss()
                } catch { self.error = error }
            }
        }
        .errorAlert($error)
    }
}
