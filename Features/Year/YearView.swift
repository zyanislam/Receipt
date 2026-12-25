import SwiftUI
import UIKit

/// Your year in receipts: swipe through them, dress each one up, save or share.
struct YearView: View {
    let summary: YearSummary

    @Environment(\.dismiss) private var dismiss
    @State private var page: YearPage
    @State private var designs: [YearPage: ReceiptDesign] = [:]
    /// Off until you say so: a story can be seen by anyone.
    @State private var showsNames = false
    @State private var showsAmounts = false
    @State private var images: [YearPage: UIImage] = [:]
    @State private var thumbnails: [ReceiptDesign: UIImage] = [:]
    @State private var saved: Set<YearPage> = []
    @State private var savedCount = 0
    @State private var error: Error?

    private let pages: [YearPage]

    init(summary: YearSummary, page: YearPage = .numbers) {
        self.summary = summary
        pages = YearPage.pages(for: summary)
        _page = State(initialValue: page)
    }

    var body: some View {
        NavigationStack {
            TabView(selection: $page) {
                ForEach(pages) { page in
                    picture(page).tag(page)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .background(Theme.Color.surface)
            .navigationTitle("\(String(summary.year)) in receipts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) { controls }
            .task(id: Look(designs: designs, showsNames: showsNames, showsAmounts: showsAmounts)) { await draw() }
            .task(id: Look(page: page, showsNames: showsNames, showsAmounts: showsAmounts)) {
                await DesignStrip.draw(card(page)) { thumbnails[$0] = $1 }
            }
            .sensoryFeedback(.selection, trigger: page)
            .sensoryFeedback(.success, trigger: savedCount)
            .errorAlert($error)
        }
    }

    /// What the pictures depend on.
    private struct Look: Equatable {
        var page: YearPage?
        var designs: [YearPage: ReceiptDesign] = [:]
        var showsNames: Bool
        var showsAmounts: Bool
    }

    private func design(_ page: YearPage) -> ReceiptDesign { designs[page] ?? page.design }
    private func card(_ page: YearPage) -> ShareCard { page.card(for: summary, showsNames: showsNames, showsAmounts: showsAmounts) }

    /// The one you're looking at first.
    private func draw() async {
        saved = []
        for page in [page] + pages.filter({ $0 != page }) {
            images[page] = ReceiptPicture.render(card(page), design: design(page), format: .story)
            await Task.yield()
            if Task.isCancelled { return }
        }
    }

    @ViewBuilder
    private func picture(_ page: YearPage) -> some View {
        if let image = images[page] {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
                .overlay { RoundedRectangle(cornerRadius: Theme.Radius.card).strokeBorder(Theme.Color.separator, lineWidth: Theme.Stroke.rule) }
                .padding(.horizontal, Theme.Space.xl)
                .padding(.vertical, Theme.Space.s)
                .accessibilityLabel(spoken(page))
        } else {
            ProgressView()
        }
    }

    /// The picture in words.
    private func spoken(_ page: YearPage) -> String {
        let card = card(page)
        let lines = card.items.map { [$0.label, $0.amount == "✓" ? "" : $0.amount].filter { !$0.isEmpty }.joined(separator: " ") }
        return ([card.wording?.above ?? "", card.title] + lines + [[card.wording?.total ?? design(page).words.total, card.total].filter { !$0.isEmpty }.joined(separator: " ")])
            .filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private var controls: some View {
        VStack(spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.s) {
                ForEach(pages) { dot in
                    Button { withAnimation(.snappy) { page = dot } } label: {
                        Capsule()
                            .fill(dot == page ? Theme.Color.textPrimary : Theme.Color.leader)
                            .frame(width: dot == page ? Theme.Space.l : Theme.Space.s, height: Theme.Space.s)
                            .frame(minHeight: Theme.Space.l)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Receipt \((pages.firstIndex(of: page) ?? 0) + 1) of \(pages.count)")
            .accessibilityAdjustableAction { direction in
                guard let index = pages.firstIndex(of: page) else { return }
                let next = index + (direction == .increment ? 1 : -1)
                if pages.indices.contains(next) { page = pages[next] }
            }
            HStack(spacing: Theme.Space.s) {
                toggle("Names", isOn: $showsNames)
                toggle("Amounts", isOn: $showsAmounts)
                Spacer(minLength: 0)
                Button(saved.count == pages.count ? "All saved ✓" : "Save all") { save(pages) }
                    .buttonStyle(.receiptChip())
                    .disabled(images.count < pages.count || saved.count == pages.count)
            }
            .padding(.horizontal, Theme.Space.m)
            DesignStrip(selected: design(page), thumbnails: thumbnails) { designs[page] = $0 }
            ReceiptActionBar(background: Theme.Color.surface) {
                Button(saved.contains(page) ? "Saved ✓" : "Save photo") { save([page]) }
                    .buttonStyle(.receiptOutline)
                    .disabled(images[page] == nil || saved.contains(page))
                    .accessibilityHint("Adds it to your photos")
                if let image = images[page], let data = image.pngData() {
                    ShareLink(item: ExportFile(name: "\(summary.year) receipt \(page.rawValue + 1).png", data: data, type: .png),
                              preview: SharePreview(card(page).title, image: Image(uiImage: image))) { Text("Share ↗") }
                        .buttonStyle(.receipt)
                }
            }
        }
        .background(Theme.Color.surface)
    }

    private func toggle(_ title: LocalizedStringKey, isOn: Binding<Bool>) -> some View {
        Button { isOn.wrappedValue.toggle() } label: {
            Label(title, systemImage: isOn.wrappedValue ? "eye" : "eye.slash")
        }
        .buttonStyle(.receiptChip(isOn: isOn.wrappedValue))
        .fixedSize()
        .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
        .accessibilityHint(isOn.wrappedValue ? "Hides them" : "Shows them on the receipts")
    }

    private func save(_ which: [YearPage]) {
        let data = which.compactMap { images[$0]?.pngData() }
        Task {
            do {
                try await PhotoSaver.save(data)
                saved.formUnion(which)
                savedCount += 1
            } catch { self.error = error }
        }
    }
}

/// On the home page around New Year: three of the receipts, and a way in.
struct YearInvitation: View {
    let summary: YearSummary
    let open: () -> Void
    let hide: () -> Void

    @State private var images: [UIImage] = []

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Button(action: open) {
                HStack(spacing: Theme.Space.m) {
                    fan
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Your \(String(summary.year)) in receipts")
                            .font(Theme.Font.headline)
                            .foregroundStyle(Theme.Color.textPrimary)
                        ReceiptCaption(String(localized: "\(summary.hangouts) hangouts"))
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            Button("Hide", systemImage: "xmark", action: hide)
                .labelStyle(.iconOnly)
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.Color.textSecondary)
                .frame(width: Theme.Size.tapTarget, height: Theme.Size.tapTarget)
                .contentShape(Rectangle())
                .buttonStyle(.plain)
                .accessibilityLabel("Hide this. It stays under Spending")
        }
        .padding(.leading, Theme.Space.m)
        .padding(.vertical, Theme.Space.s)
        .background(Theme.Color.card, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
        .task {
            images = YearPage.pages(for: summary).prefix(3).compactMap {
                ReceiptPicture.render($0.card(for: summary, showsNames: false, showsAmounts: false), design: $0.design, format: .story, scale: 1)
            }
        }
    }

    private var fan: some View {
        ZStack {
            ForEach(images.indices.reversed(), id: \.self) { index in
                Image(uiImage: images[index])
                    .resizable()
                    .scaledToFill()
                    .frame(width: Theme.Size.yearCard.width, height: Theme.Size.yearCard.height)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.avatar / 2))
                    .rotationEffect(.degrees(Double(index - 1) * 10), anchor: .bottom)
                    .offset(x: CGFloat(index - 1) * Theme.Space.s)
            }
        }
        .frame(width: Theme.Size.yearCard.width * 2.2, height: Theme.Size.yearCard.height * 1.15)
        .accessibilityHidden(true)
    }
}
