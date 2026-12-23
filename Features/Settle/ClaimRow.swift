import SplitKit
import SwiftUI

/// A payment someone says they made. It counts as paid once whoever gets the money confirms it.
struct ClaimRow: View {
    let request: PaymentRequest
    let hangout: Hangout
    let formatter: MoneyFormatter
    /// Outside the hangout's own page, says which one it is.
    var showsHangout = false
    @Binding var error: Error?

    @Environment(AppServices.self) private var services
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var working = false
    @State private var link: PaymentLink?

    var body: some View {
        let receiver = hangout.person(request.receiverID)
        let spoken = TransferLabel.spoken(from: request.payerID, to: request.receiverID, amount: request.amount,
                                          hangout: hangout, formatter: formatter)
        Group {
            if receiver?.isMe == true {
                card(spoken: spoken)
                    .receiptRow(rule: false)
            } else {
                row(receiver: receiver, spoken: spoken)
                    .receiptRow()
            }
        }
        .disabled(working)
        .paymentLinkSheet($link)
    }

    private var actions: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s))
            : AnyLayout(HStackLayout(spacing: Theme.Space.s))
    }

    /// Yours to answer, so it's hard to miss.
    private func card(spoken: String) -> some View {
        AttentionCard {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Label("\(hangout.person(request.payerID)?.name ?? String(localized: "Someone")) says they paid you",
                      systemImage: "bell.badge.fill")
                    .labelStyle(CompactLabelStyle())
                    .font(Theme.Font.headline)
                Text(formatter.string(request.amount))
                    .font(Theme.Font.amountHero)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(showsHangout ? String(localized: "For \(hangout.title). Did it arrive?") : String(localized: "Did it arrive?"))
                    .font(Theme.Font.body)
            }
            .accessibilityElement(children: .combine)
            actions {
                Button("Yes, I got it") { run { try await services.mail.confirm(request) } }
                    .buttonStyle(AttentionButtonStyle())
                    .accessibilityLabel("Yes, it arrived: \(spoken)")
                Button("Not yet") { run { try await services.mail.reject(request) } }
                    .buttonStyle(AttentionButtonStyle(prominent: false))
                    .accessibilityLabel("It hasn't arrived: \(spoken)")
                    .accessibilityHint("Asks them to check")
            }
        }
    }

    /// Between other people, or paid by you: someone else answers.
    private func row(receiver: Person?, spoken: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            TransferLabel(from: request.payerID, to: request.receiverID, amount: request.amount,
                          hangout: hangout, formatter: formatter)
            ReceiptCaption(String(localized: "Waiting for \(receiver?.name ?? "") to confirm"))
            actions {
                Button("They got it", systemImage: "checkmark") {
                    run { try await services.mail.confirm(request) }
                }
                .buttonStyle(.receiptChip(isOn: true))
                .accessibilityLabel("Confirm it arrived: \(spoken)")
                AskMenu(title: String(localized: "Remind"), spoken: receiver?.name ?? "") {
                    run { link = try await services.mail.link(for: request, in: hangout) }
                } email: {
                    run { try await services.mail.remind(request, in: hangout) }
                }
            }
        }
    }

    private func run(_ action: @escaping () async throws -> Void) {
        Task {
            working = true
            defer { working = false }
            do { try await action() } catch { self.error = error }
        }
    }
}
