import PhotosUI
import SwiftUI
import UIKit

/// Pick a design, then save the picture or send it. Shows it exactly as it will be sent.
struct ShareImageSheet: View {
    let hangout: Hangout

    @Environment(\.dismiss) private var dismiss
    @Environment(AppServices.self) private var services
    @State private var format: ReceiptFormat
    @State private var showsAmounts = true
    /// Behind the receipt. Only in the picture you make: it isn't kept.
    @State private var photo: UIImage?
    @State private var picked: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var thumbnails: [ReceiptDesign: UIImage] = [:]
    @State private var savedCount = 0
    @State private var isSaved = false
    @State private var error: Error?

    init(hangout: Hangout, format: ReceiptFormat = .receipt, photo: UIImage? = nil) {
        self.hangout = hangout
        _photo = State(initialValue: photo)
        _format = State(initialValue: format)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
                        .overlay { RoundedRectangle(cornerRadius: Theme.Radius.card).strokeBorder(Theme.Color.separator, lineWidth: Theme.Stroke.rule) }
                        .padding(.horizontal, format == .story ? Theme.Space.xl * 2 : Theme.Space.m)
                        .padding(.vertical, Theme.Space.s)
                        .accessibilityLabel("Receipt for \(hangout.title), \(design.name) design")
                        .id(design)
                        .transition(.push(from: .bottom).combined(with: .opacity))
                } else {
                    ProgressView().padding(Theme.Space.xl)
                }
            }
            .animation(.snappy, value: design)
            .background(Theme.Color.surface)
            .navigationTitle("Share as image")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) { controls }
            .task(id: Choice(design: design, format: format, showsAmounts: showsAmounts, photo: photo)) {
                isSaved = false
                image = ReceiptPicture.render(card, design: design, format: format, showsAmounts: showsAmounts, photo: photo)
            }
            .onChange(of: picked) { _, item in
                guard let item else { return }
                picked = nil
                Task {
                    // Small enough for a story, and nothing of where it was taken comes along.
                    guard let data = try? await item.loadTransferable(type: Data.self), let full = UIImage(data: data),
                          let small = await full.byPreparingThumbnail(ofSize: Self.fitting(full.size)) else {
                        error = ServiceError.notAPhoto
                        return
                    }
                    photo = small
                }
            }
            .task { await DesignStrip.draw(card) { thumbnails[$0] = $1 } }
            .sensoryFeedback(.selection, trigger: design)
            .sensoryFeedback(.success, trigger: savedCount)
            .errorAlert($error)
        }
    }

    private struct Choice: Equatable {
        var design: ReceiptDesign
        var format: ReceiptFormat
        var showsAmounts: Bool
        var photo: UIImage?
    }

    private static func fitting(_ size: CGSize) -> CGSize {
        let scale = min(1, Theme.Size.story.height * 3 / max(size.width, size.height, 1))
        return CGSize(width: size.width * scale, height: size.height * scale)
    }

    private var design: ReceiptDesign { services.settings.design(for: hangout.id) }

    private var controls: some View {
        VStack(spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.s) {
                ForEach(ReceiptFormat.allCases, id: \.self) { option in
                    Button(option.name) { format = option }
                        .buttonStyle(.receiptChip(isOn: option == format))
                        .accessibilityAddTraits(option == format ? .isSelected : [])
                }
                Spacer(minLength: 0)
                if photo == nil {
                    PhotosPicker(selection: $picked, matching: .images) { Label("Your photo", systemImage: "photo") }
                        .buttonStyle(.receiptChip())
                        .accessibilityHint("Puts it behind the receipt")
                } else {
                    Button("Remove photo", systemImage: "xmark") { photo = nil }
                        .buttonStyle(.receiptChip())
                }
            }
            .padding(.horizontal, Theme.Space.m)
            if format == .story {
                HStack(alignment: .firstTextBaseline) {
                    Text("Leaves out who came and who owes whom.").receiptFooter()
                    Spacer(minLength: Theme.Space.s)
                    Button(showsAmounts ? "Hide amounts" : "Show amounts") { showsAmounts.toggle() }
                        .font(Theme.Font.callout)
                        .foregroundStyle(Theme.Color.accent)
                }
                .padding(.horizontal, Theme.Space.m)
            }
            DesignStrip(selected: design, thumbnails: thumbnails) { services.settings.setDesign($0, for: hangout.id) }
            ReceiptActionBar(background: Theme.Color.surface) {
                Button(isSaved ? "Saved ✓" : "Save photo") { save() }
                    .buttonStyle(.receiptOutline)
                    .disabled(image == nil || isSaved)
                    .accessibilityHint("Adds it to your photos")
                if let image, let data = image.pngData() {
                    ShareLink(item: ExportFile(name: card.fileName, data: data, type: .png),
                              preview: SharePreview(card.title, image: Image(uiImage: image))) { Text("Share ↗") }
                        .buttonStyle(.receipt)
                }
            }
        }
        .padding(.top, Theme.Space.s)
        .background(Theme.Color.surface)
    }

    private func save() {
        guard let data = image?.pngData() else { return }
        Task {
            do {
                try await PhotoSaver.save([data])
                isSaved = true
                savedCount += 1
            } catch { self.error = error }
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
    ShareImageSheet(hangout: hangout)
        .environment(services)
        .modelContainer(container)
}
