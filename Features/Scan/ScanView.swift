import PhotosUI
import SwiftUI

/// Photograph a receipt, check what was read, and add it as an expense. Several photos make one receipt;
/// another receipt is added on purpose.
struct ScanView: View {
    @State var model: ScanModel

    @Environment(\.dismiss) private var dismiss
    @State private var usingCamera = false
    @State private var choosing = false
    @State private var picked: [PhotosPickerItem] = []
    /// The receipt the next photos belong to. Nil makes a new one.
    @State private var target: UUID?
    @State private var confirmingDiscard = false
    @State private var error: Error?

    var body: some View {
        NavigationStack {
            Group {
                if let progress = model.progress {
                    working(progress)
                } else if model.receipts.count == 1, let receipt = model.receipts.first {
                    review(receipt)
                } else {
                    list
                }
            }
            .background(Theme.Color.surface)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: UUID.self) { id in
                if let receipt = model.receipts.first(where: { $0.id == id }) { review(receipt) }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if model.receipts.isEmpty { dismiss() } else { confirmingDiscard = true } }
                }
                if !model.receipts.isEmpty && !model.isWorking {
                    ToolbarItem(placement: .primaryAction) {
                        Menu("Another receipt", systemImage: "plus") {
                            if ReceiptCamera.isAvailable { Button("Camera", systemImage: "camera") { addPhotos(to: nil, usingCamera: true) } }
                            Button("Photos", systemImage: "photo.on.rectangle") { addPhotos(to: nil, usingCamera: false) }
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !model.receipts.isEmpty && !model.isWorking {
                    ReceiptActionBar(background: Theme.Color.surface) {
                        Button(saveLabel, action: save)
                            .buttonStyle(.receipt)
                            .disabled(!model.canSave)
                            .accessibilityIdentifier("addReceipts")
                    }
                }
            }
            .interactiveDismissDisabled(!model.receipts.isEmpty || model.isWorking)
            .confirmationDialog(model.receipts.count == 1 ? "Throw this receipt away?" : "Throw these receipts away?",
                                isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button("Throw away", role: .destructive) { dismiss() }
            }
            .fullScreenCover(isPresented: $usingCamera) {
                ReceiptCamera { photos in
                    usingCamera = false
                    read(photos)
                }
            }
            .photosPicker(isPresented: $choosing, selection: $picked, maxSelectionCount: 10, selectionBehavior: .ordered, matching: .images)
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
            .task { model.getReady() }
            // A locked screen would pause the reading.
            .onChange(of: model.isWorking) { _, isWorking in UIApplication.shared.isIdleTimerDisabled = isWorking }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        }
    }

    private func review(_ receipt: ScanModel.Receipt) -> some View {
        ScanReviewView(model: model, receipt: $model.receipts.following(receipt)) { usingCamera in
            addPhotos(to: receipt.id, usingCamera: usingCamera)
        }
    }

    private var list: some View {
        ScrollView {
            VStack(spacing: Theme.Space.s + 4) {
                if model.receipts.isEmpty { intro }
                ForEach(model.receipts) { receipt in
                    NavigationLink(value: receipt.id) { card(receipt) }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Remove", systemImage: "trash", role: .destructive) { model.receipts.removeAll { $0.id == receipt.id } }
                        }
                }
            }
            .padding(Theme.Space.m)
            .animation(.snappy, value: model.receipts.map(\.id))
        }
    }

    private func working(_ progress: ScanModel.Progress) -> some View {
        VStack(spacing: Theme.Space.m) {
            ProgressView().controlSize(.large)
            switch progress {
            case .reading(let photo, let count):
                Text(count == 1 ? "Reading the photo…" : "Reading photo \(photo) of \(count)…")
            case .checking:
                Text("Checking names and sums…")
            }
        }
        .font(Theme.Font.body)
        .foregroundStyle(Theme.Color.textSecondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        switch model.receipts.count {
        case 0: String(localized: "Scan a receipt")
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
            Text("Take as many photos of one receipt as you like. They become one list, and you say who had what.")
                .font(Theme.Font.body)
                .foregroundStyle(Theme.Color.textPrimary)
                .multilineTextAlignment(.center)
            sources
            Text("Read on this iPhone. Photos are never sent anywhere.")
                .receiptFooter()
        }
        .padding(.top, Theme.Space.xl)
    }

    private var sources: some View {
        HStack(spacing: Theme.Space.s + 2) {
            if ReceiptCamera.isAvailable {
                Button("Camera", systemImage: "camera") { addPhotos(to: nil, usingCamera: true) }
                    .buttonStyle(ReceiptButtonStyle(prominent: true))
            }
            Button("Photos", systemImage: "photo.on.rectangle") { addPhotos(to: nil, usingCamera: false) }
                .buttonStyle(ReceiptButtonStyle(prominent: !ReceiptCamera.isAvailable))
        }
    }

    private func addPhotos(to id: UUID?, usingCamera camera: Bool) {
        target = id
        if camera { usingCamera = true } else { choosing = true }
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
            if let total = receipt.total { AmountText(money: total, formatter: receipt.formatter) }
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
        if model.receipts.contains(where: { !$0.separate.isEmpty }) { return String(localized: "One receipt or more?") }
        if model.receipts.contains(where: { $0.total != nil && $0.cost.cost == nil }) { return String(localized: "What was it in \(model.formatter.currencyCode)?") }
        guard let total = model.combinedTotal else { return String(localized: "Enter every total") }
        let amount = model.formatter.string(total)
        return model.receipts.count == 1 ? String(localized: "Add \(amount)") : String(localized: "Add \(model.receipts.count) receipts · \(amount)")
    }

    private func read(_ photos: [Data]) {
        guard !photos.isEmpty else { return }
        Task { do { try await model.add(photos, to: target) } catch { self.error = error } }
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
