import SwiftUI
import UIKit

/// Every receipt design, small, in a row to pick from.
struct DesignStrip: View {
    let selected: ReceiptDesign
    let thumbnails: [ReceiptDesign: UIImage]
    let pick: (ReceiptDesign) -> Void

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Space.s + Theme.Space.xs) {
                    ForEach(ReceiptDesign.allCases) { option in
                        let isOn = option == selected
                        Button { pick(option) } label: {
                            VStack(spacing: Theme.Space.xs) {
                                thumbnail(option)
                                    .frame(width: Theme.Size.designThumbnail.width, height: Theme.Size.designThumbnail.height)
                                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.tile))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: Theme.Radius.tile)
                                            .strokeBorder(isOn ? Theme.Color.textPrimary : Theme.Color.separator,
                                                          lineWidth: isOn ? Theme.Stroke.heavy : Theme.Stroke.rule)
                                    }
                                Text(option.name)
                                    .font(Theme.Font.pill)
                                    .foregroundStyle(isOn ? Theme.Color.textPrimary : Theme.Color.textSecondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(option.name)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                        .accessibilityIdentifier("design-\(option.rawValue)")
                    }
                }
                .padding(.horizontal, Theme.Space.m)
            }
            .onAppear { scroll.scrollTo(selected, anchor: .center) }
            .onChange(of: selected) { _, new in withAnimation(.snappy) { scroll.scrollTo(new, anchor: .center) } }
        }
    }

    @ViewBuilder
    private func thumbnail(_ option: ReceiptDesign) -> some View {
        if let image = thumbnails[option] {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            option.look.paper
        }
    }

    /// One at a time, so the screen opens straight away.
    static func draw(_ card: ShareCard, done: (ReceiptDesign, UIImage) -> Void) async {
        for option in ReceiptDesign.allCases {
            await Task.yield()
            if Task.isCancelled { return }
            if let image = ReceiptPicture.render(card, design: option, format: .story, scale: 1) { done(option, image) }
        }
    }
}
