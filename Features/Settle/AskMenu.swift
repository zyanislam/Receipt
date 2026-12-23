import SwiftUI

/// Tells someone about a payment: with a link you send yourself, or by email.
struct AskMenu: View {
    let title: String
    /// Said by VoiceOver after the title.
    let spoken: String
    let sendLink: () -> Void
    let email: () -> Void

    var body: some View {
        Menu {
            Button("Send link", systemImage: "link", action: sendLink)
            Button("Email", systemImage: "envelope", action: email)
        } label: {
            Label(title, systemImage: "paperplane")
        }
        .buttonStyle(.receiptChip())
        .accessibilityLabel("\(title): \(spoken)")
    }
}

/// The iPhone's share sheet, for a link that's made only once you ask for it.
struct PaymentLinkSheet: UIViewControllerRepresentable {
    let link: PaymentLink

    func makeUIViewController(context: Context) -> UIActivityViewController {
        // Apart, because some apps take only the link.
        UIActivityViewController(activityItems: [Item(link: link, isLink: false), Item(link: link, isLink: true)],
                                 applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}

    /// The message or the link. Copying gives one text with both, or pasting could lose the link.
    private final class Item: NSObject, UIActivityItemSource {
        let link: PaymentLink
        let isLink: Bool

        init(link: PaymentLink, isLink: Bool) {
            self.link = link
            self.isLink = isLink
        }

        func activityViewControllerPlaceholderItem(_ controller: UIActivityViewController) -> Any {
            isLink ? link.url : link.message
        }

        func activityViewController(_ controller: UIActivityViewController,
                                    itemForActivityType type: UIActivity.ActivityType?) -> Any? {
            if type == .copyToPasteboard { return isLink ? nil : link.text }
            return isLink ? link.url : link.message
        }
    }
}

extension View {
    func paymentLinkSheet(_ link: Binding<PaymentLink?>) -> some View {
        sheet(item: link) {
            PaymentLinkSheet(link: $0)
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
        }
    }
}
