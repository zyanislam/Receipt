import PhotosUI
import SwiftUI

/// Photograph one receipt or several, check what was read, and add them all as expenses.
struct ScanView: View {
    @State var model: ScanModel

    @Environment(\.dismiss) private var dismiss
    @State private var usingCamera = false
    @State private var choosing = false
    @State private var picked: [PhotosPickerItem] = []
    @State private var confirmingDiscard = false
    @State private var error: Error?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.Space.s + 4) {
                    if model.receipts.isEmpty && model.reading == 0 {
                        intro
                    }
                    ForEach(model.receipts) { receipt in
                        NavigationLink(value: receipt.id) { card(receipt) }
                            .buttonStyle(.plain)
                            .contextMenu {
                                if receipt.id != model.receipts.first?.id {
                                    Button("Same receipt as the one above", systemImage: "arrow.up.to.line") { model.joinPrevious(receipt.id) }
                                }
                                Button("Remove", systemImage: "trash", role: .destructive) { model.receipts.removeAll { $0.id == receipt.id } }
                            }
                    }
                    if model.reading > 0 {
                        HStack(spacing: Theme.Space.s + 4) {
                            ProgressView()
                            Text(model.reading == 1 ? "Reading a receipt…" : "Reading \(model.reading) receipts…")
                                .font(Theme.Font.callout)
                                .foregroundStyle(Theme.Color.textSecondary)
                        }
                        .padding(Theme.Space.m)
                    }
                    if !model.receipts.isEmpty { more }
                }
                .padding(Theme.Space.m)
                .animation(.snappy, value: model.receipts.map(\.id))
            }
            .background(Theme.Color.surface)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: UUID.self) { id in
                if let index = model.receipts.firstIndex(where: { $0.id == id }) {
                    ScanReviewView(model: model, receipt: $model.receipts[index])
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if model.receipts.isEmpty { dismiss() } else { confirmingDiscard = true } }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !model.receipts.isEmpty {
                    ReceiptActionBar(background: Theme.Color.surface) {
                        Button(saveLabel, action: save)
                            .buttonStyle(.receipt)
                            .disabled(!model.canSave)
                            .accessibilityIdentifier("addReceipts")
                    }
                }
            }
            .interactiveDismissDisabled(!model.receipts.isEmpty)
            .confirmationDialog("Throw these receipts away?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button("Throw away", role: .destructive) { dismiss() }
            }
            .fullScreenCover(isPresented: $usingCamera) {
                DocumentCamera { pages in
                    usingCamera = false
                    read(pages)
                }
                .ignoresSafeArea()
            }
            .photosPicker(isPresented: $choosing, selection: $picked, maxSelectionCount: 10, matching: .images)
            .onChange(of: picked) { _, items in
                guard !items.isEmpty else { return }
                picked = []
                Task {
                    var photos: [Data] = []
                    for item in items { photos.append((try? await item.loadTransferable(type: Data.self)) ?? Data()) }
                    read(photos)
                }
            }
            .errorAlert($error)
        }
    }

    private var title: String {
        switch model.receipts.count {
        case 0: String(localized: "Scan receipts")
        case 1: String(localized: "Check the receipt")
        default: String(localized: "Check \(model.receipts.count) receipts")
        }
    }

    private var intro: some View {
        VStack(spacing: Theme.Space.l) {
            Image(systemName: "doc.text.viewfinder")
                .font(Theme.Font.amountHero)
                .foregroundStyle(Theme.Color.textPrimary)
                .frame(width: Theme.Size.avatarHero, height: Theme.Size.avatarHero)
                .background(Theme.Color.quiet, in: Circle())
                .accessibilityHidden(true)
            Text("Take a photo of each receipt. The app reads what was bought, and you say who had what.")
                .font(Theme.Font.body)
                .foregroundStyle(Theme.Color.textPrimary)
                .multilineTextAlignment(.center)
            sources(filled: true)
            Text("Read on this iPhone. Photos are never sent anywhere.")
                .receiptFooter()
        }
        .padding(.top, Theme.Space.xl)
    }

    private var more: some View {
        VStack(spacing: Theme.Space.s) {
            sources(filled: false)
            if model.receipts.count > 1 {
                Text("One receipt in two photos? Hold the second one to join them.").receiptFooter()
            }
        }
        .padding(.top, Theme.Space.s)
    }

    private func sources(filled: Bool) -> some View {
        HStack(spacing: Theme.Space.s + 2) {
            if DocumentCamera.isAvailable {
                Button("Camera", systemImage: "camera") { usingCamera = true }
                    .buttonStyle(ReceiptButtonStyle(prominent: filled))
            }
            Button("Photos", systemImage: "photo.on.rectangle") { choosing = true }
                .buttonStyle(ReceiptButtonStyle(prominent: filled && !DocumentCamera.isAvailable))
        }
    }

    private func card(_ receipt: ScanModel.Receipt) -> some View {
        HStack(spacing: Theme.Space.s + 4) {
            ReceiptThumbnail(photo: receipt.pages.first)
            VStack(alignment: .leading, spacing: 3) {
                Text(receipt.title.isEmpty ? String(localized: "Receipt") : receipt.title)
                    .font(Theme.Font.headline)
                    .foregroundStyle(Theme.Color.textPrimary)
                    .lineLimit(2)
                if let warning = model.warning(for: receipt) {
                    ReceiptCaption(warning, color: Theme.Color.negative)
                } else {
                    ReceiptCaption(receipt.items.isEmpty ? String(localized: "Split equally") : String(localized: "\(receipt.items.count) items"))
                }
            }
            Spacer(minLength: 0)
            if let total = model.total(of: receipt) { AmountText(money: total, formatter: model.formatter) }
            Image(systemName: "chevron.right")
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.Color.textSecondary)
        }
        .padding(Theme.Space.m)
        .background(Theme.Color.card, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var saveLabel: String {
        guard let total = model.combinedTotal else { return String(localized: "Enter every total") }
        let amount = model.formatter.string(total)
        return model.receipts.count == 1 ? String(localized: "Add \(amount)") : String(localized: "Add \(model.receipts.count) receipts · \(amount)")
    }

    private func read(_ photos: [Data]) {
        guard !photos.isEmpty else { return }
        Task { do { try await model.add(photos) } catch { self.error = error } }
    }

    private func save() {
        do {
            try model.save()
            dismiss()
        } catch { self.error = error }
    }
}

/// A small upright picture of a receipt.
struct ReceiptThumbnail: View {
    let photo: Data?

    var body: some View {
        ZStack {
            Theme.Color.quiet
            if let photo, let image = PhotoCache.image(photo) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "doc.text").foregroundStyle(Theme.Color.textSecondary)
            }
        }
        .frame(width: Theme.Size.tile, height: Theme.Size.thumbnail)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.avatar))
        .accessibilityHidden(true)
    }
}
