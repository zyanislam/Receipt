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
        UIActivityViewController(activityItems: [link.message, link.url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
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
