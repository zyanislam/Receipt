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

    var body: some View {
        let receiver = hangout.person(request.receiverID)
        let isMine = receiver?.isMe == true
        let spoken = TransferLabel.spoken(from: request.payerID, to: request.receiverID, amount: request.amount,
                                          hangout: hangout, formatter: formatter)
        let actions = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: Theme.Space.s))

        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            TransferLabel(from: request.payerID, to: request.receiverID, amount: request.amount,
                          hangout: hangout, formatter: formatter)
            ReceiptCaption(showsHangout ? hangout.title : isMine ? String(localized: "Did it arrive?")
                                  : String(localized: "Waiting for \(receiver?.name ?? "") to confirm"))
            actions {
                Button(isMine ? "I got it" : "They got it", systemImage: "checkmark") {
                    run { try await services.mail.confirm(request) }
                }
                .buttonStyle(.receiptChip(isOn: true))
                .accessibilityLabel("Confirm it arrived: \(spoken)")
                if isMine {
                    Button("Not yet") { run { try await services.mail.reject(request) } }
                        .buttonStyle(.receiptChip())
                        .accessibilityLabel("It hasn't arrived: \(spoken)")
                        .accessibilityHint("Emails them to check")
                } else if receiver?.email != nil {
                    Button("Remind", systemImage: "envelope") {
                        run { try await services.mail.remind(request, in: hangout) }
                    }
                    .buttonStyle(.receiptChip())
                    .accessibilityLabel("Remind \(receiver?.name ?? "") by email")
                }
            }
            .disabled(working)
        }
        .receiptRow()
    }

    private func run(_ action: @escaping () async throws -> Void) {
        Task {
            working = true
            defer { working = false }
            do { try await action() } catch { self.error = error }
        }
    }
}
