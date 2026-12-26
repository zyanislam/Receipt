import SplitKit
import SwiftUI

/// Who pays whom. Each open row says what you can do: mark it paid, record part of it, or remind them.
struct SettleView: View {
    let hangout: Hangout

    @Environment(AppServices.self) private var services
    @State private var error: Error?
    @State private var paying: PaymentTarget?
    @State private var showingImage = false
    @State private var justPaid: JustPaid?
    /// The payment that was just made.
    @State private var ticked: UUID?
    @State private var timesAllSquare = 0
    @State private var sending: Set<String> = []
    @State private var needsEmail: EmailTarget?
    @State private var emailText = ""
    @State private var link: FriendLink?
    @State private var emailingEveryone = false
    @Environment(\.dynamicTypeSize) private var typeSize

    struct PaymentTarget: Identifiable {
        var transfer: Transfer
        var kind: Payment.Kind
        /// With the amount: after part of it was paid, the rest is a new question.
        var id: String { "\(transfer.from.rawValue)-\(transfer.to.rawValue)-\(kind.rawValue)-\(transfer.amount.minor)" }
    }

    /// Someone to email who has no address yet.
    struct EmailTarget {
        var payment: PaymentTarget
        var person: Person
    }

    /// The last payment marked here, for the Undo bar.
    struct JustPaid {
        var payment: Payment
        var message: String
    }

    var body: some View {
        let calculation = services.hangouts.calculate(hangout)
        let formatter = hangout.formatter
        let payments = (hangout.payments ?? []).sorted { $0.paidAt > $1.paidAt }

        List {
            switch calculation {
            case .failure(let splitError):
                Label(SplitErrorText.message(for: splitError, in: hangout), systemImage: "exclamationmark.triangle")
                    .font(Theme.Font.body)
                    .foregroundStyle(Theme.Color.negative)
                    .receiptRow()
            case .success(let result):
                let picking = services.mail.picks(in: hangout).map(\.expense.title)
                let claims = services.mail.claims(in: hangout)
                // First: it's what a notification opens this page for.
                ConfirmSection(hangout: hangout, error: $error)
                if !picking.isEmpty {
                    Text("Friends are still picking what they had: \(picking.formatted(.list(type: .and))). These amounts may change.")
                        .receiptFooter()
                        .receiptRow()
                }
                let others = claims.filter { hangout.person($0.receiverID)?.isMe != true }
                if !others.isEmpty {
                    Section {
                        ForEach(others) { ClaimRow(request: $0, hangout: hangout, formatter: formatter, error: $error) }
                    } header: {
                        Text("Says paid · \(others.count)").receiptHeader()
                    }
                }
                if !(result.transfers.isEmpty && payments.isEmpty) {
                    progressHeader(SettleProgress(result: result, payments: payments), formatter: formatter)
                }
                // A payment someone says they made is listed there, not twice.
                let toPay = result.transfers.filter { transfer in !claims.contains { $0.matches(transfer, kind: .settlement) } }
                let ious = result.ious.filter { transfer in !claims.contains { $0.matches(transfer, kind: .iou) } }
                if !result.transfers.isEmpty {
                    styleChoice
                }
                if result.transfers.isEmpty {
                    VStack(spacing: Theme.Space.l) {
                        AllSquare()
                        Text("Nobody owes anything for \(hangout.title).")
                            .font(Theme.Font.body)
                            .foregroundStyle(Theme.Color.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Theme.Space.xl)
                    .accessibilityElement(children: .combine)
                    .receiptRow(rule: false)
                } else if !toPay.isEmpty {
                    Section {
                        emailEveryone(toPay)
                        ForEach(toPay, id: \.self) { transfer in
                            openRow(transfer, kind: .settlement, payments: payments, formatter: formatter,
                                    calculation: calculation)
                        }
                    } header: {
                        Text("To pay · \(toPay.count)").receiptHeader()
                    }
                }

                if !ious.isEmpty {
                    Section {
                        ForEach(ious, id: \.self) { transfer in
                            openRow(transfer, kind: .iou, payments: payments, formatter: formatter,
                                    calculation: calculation)
                        }
                    } header: {
                        Text("IOU · outside this bill").receiptHeader()
                    }
                }
            }

            if !payments.isEmpty {
                Section {
                    ForEach(payments) { payment in
                        SelectableRow(isOn: true) {
                            undo(payment)
                        } label: {
                            TransferLabel(from: payment.fromID, to: payment.toID,
                                          amount: Money(minor: payment.amountMinor), hangout: hangout,
                                          formatter: formatter, payment: payment)
                                .paidTick(ticked == payment.id)
                        }
                        .receiptRow()
                        .accessibilityHint("Marks this as not paid")
                        .swipeActions {
                            Button("Delete", systemImage: "trash", role: .destructive) { undo(payment) }
                                .tint(Theme.Color.swipeDelete)
                        }
                    }
                } header: {
                    Text("Paid · tap to undo").receiptHeader()
                }
            }
        }
        .receiptList()
        .navigationTitle("Settle up")
        .navigationBarTitleDisplayMode(.large)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                if let justPaid {
                    UndoBar(message: justPaid.message) { undo(justPaid.payment) }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                ReceiptActionBar {
                    ShareLink(item: SummaryFormatter(hangout: hangout, instructions: services.settings.paymentInstructions)
                        .hangoutText(calculation)) {
                        Label("Send text", systemImage: "text.bubble")
                    }
                    .buttonStyle(.receiptOutline)
                    Button("Send receipt", systemImage: "photo") { showingImage = true }
                        .buttonStyle(.receipt)
                }
            }
        }
        .paperFall(timesAllSquare)
        .animation(.snappy, value: payments.count)
        .animation(.snappy, value: services.mail.requests)
        .refreshable { await services.mail.refresh() }
        // Also closes requests for anything just marked paid.
        .task(id: payments.count) {
            services.mail.activity.markRead { $0.hangoutID == hangout.id }
            await services.mail.refresh()
        }
        .alert("Email for \(needsEmail?.person.displayName ?? "")",
               isPresented: Binding(get: { needsEmail != nil }, set: { if !$0 { needsEmail = nil } }),
               presenting: needsEmail) { target in
            TextField("Email", text: $emailText)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Cancel", role: .cancel) {}
            Button("Save and email") {
                do {
                    try services.people.setEmail(emailText, of: target.person)
                    email(target.payment)
                } catch { self.error = error }
            }
        } message: { _ in
            Text("Saved with this person, so you only add it once.")
        }
        .animation(.snappy, value: justPaid?.payment.id)
        .sensoryFeedback(.success, trigger: payments.count)
        .task(id: justPaid?.payment.id) {
            guard justPaid != nil else { return }
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { justPaid = nil }
        }
        .sheet(isPresented: $showingImage) {
            ShareImageSheet(hangout: hangout)
        }
        .friendLinkSheet($link)
        .sheet(item: $paying) { target in
            PaymentSheet(hangout: hangout, transfer: target.transfer, kind: target.kind)
                .id(target.id)
        }
        .errorAlert($error)
    }

    private var styleChoice: some View {
        let style = Binding<SettleUpStyle> {
            SettleUpStyle(rawValue: hangout.settlementStyle) ?? .simplified
        } set: { newValue in
            do { try services.hangouts.setSettleUpStyle(newValue, of: hangout) } catch { self.error = error }
        }
        return VStack(alignment: .leading, spacing: Theme.Space.xs) {
            ReceiptChoice(title: String(localized: "Style"), options: SettleUpStyle.allCases,
                          selection: style) { $0.shortLabel }
            Text(style.wrappedValue.explanation)
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.Color.textSecondary)
        }
        .animation(.default, value: hangout.settlementStyle)
        .receiptRow()
    }

    private func progressHeader(_ progress: SettleProgress, formatter: MoneyFormatter) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s + 2) {
            AdaptiveRow {
                ReceiptCaption("Received")
            } trailing: {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                    AmountText(money: progress.received, formatter: formatter, tone: .positive, size: .large)
                    Text("/ \(formatter.string(progress.total))")
                        .font(Theme.Font.subheadline)
                        .lineLimit(1)
                        .foregroundStyle(Theme.Color.textSecondary)
                }
            }
            ReceiptProgress(fraction: progress.fraction)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SpokenText.received(progress, formatter: formatter))
        .accessibilityValue(Text(progress.fraction, format: .percent.precision(.fractionLength(0))))
        .receiptRow(rule: false)
    }

    private func openRow(_ transfer: Transfer, kind: Payment.Kind, payments: [Payment], formatter: MoneyFormatter,
                         calculation: Result<HangoutResult, SplitError>) -> some View {
        let paidSoFar = payments
            .filter { $0.kind == kind && $0.fromID == transfer.from.rawValue && $0.toID == transfer.to.rawValue }
            .reduce(Money.zero) { $0 + Money(minor: $1.amountMinor) }
        let payer = hangout.person(transfer.from.rawValue)
        let spoken = TransferLabel.spoken(from: transfer.from.rawValue, to: transfer.to.rawValue,
                                          amount: transfer.amount, hangout: hangout, formatter: formatter)
        let actions = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: Theme.Space.s))

        return VStack(alignment: .leading, spacing: Theme.Space.xs) {
            TransferLabel(from: transfer.from.rawValue, to: transfer.to.rawValue, amount: transfer.amount,
                          hangout: hangout, formatter: formatter, paidSoFar: paidSoFar)
            if let request = services.mail.request(for: transfer, kind: kind, in: hangout) {
                ReceiptCaption(asked(request))
            }
            actions {
                Button("Mark paid", systemImage: "checkmark") { markPaid(transfer, kind: kind, formatter: formatter) }
                    .buttonStyle(.receiptChip(isOn: true))
                    .accessibilityLabel("Mark paid: \(spoken)")
                Button("Paid part") { paying = PaymentTarget(transfer: transfer, kind: kind) }
                    .buttonStyle(.receiptChip())
                    .accessibilityLabel("Record part of it, or how it was paid: \(spoken)")
                if services.mail.isConnected {
                    let target = PaymentTarget(transfer: transfer, kind: kind)
                    AskMenu(title: askLabel(target), spoken: spoken) { sendLink(target) } email: { email(target) }
                        .disabled(sending.contains(target.id))
                } else if kind == .settlement, let payer, !payer.isMe {
                    ShareLink(item: SummaryFormatter(hangout: hangout, instructions: services.settings.paymentInstructions)
                        .personText(payer, calculation)) {
                        Label("Remind", systemImage: "paperplane")
                    }
                    .buttonStyle(.receiptChip())
                    .accessibilityLabel("Remind \(payer.displayName)")
                }
            }
        }
        .receiptRow()
        .swipeActions {
            Button("Mark paid", systemImage: "checkmark") { markPaid(transfer, kind: kind, formatter: formatter) }
                .tint(Theme.Color.swipeAction)
        }
    }

    private func asked(_ request: PaymentRequest) -> String {
        let day = Date.FormatStyle.dateTime.day().month(.abbreviated)
        if let mailed = request.mailedDate { return String(localized: "Emailed \(mailed.formatted(day))") }
        guard request.canMail == false else { return String(localized: "Email waiting to be sent") }
        // Not "sent": iOS doesn't say for sure what happened in the share sheet.
        return request.createdDate.map { String(localized: "Link made \($0.formatted(day))") } ?? String(localized: "Link made")
    }

    private func askLabel(_ target: PaymentTarget) -> String {
        if sending.contains(target.id) { return String(localized: "One moment…") }
        if hangout.person(target.transfer.from.rawValue)?.isMe == true { return String(localized: "Say I paid") }
        return services.mail.request(for: target.transfer, kind: target.kind, in: hangout) == nil
            ? String(localized: "Ask") : String(localized: "Remind")
    }

    private func sendLink(_ target: PaymentTarget) {
        Task {
            sending.insert(target.id)
            defer { sending.remove(target.id) }
            do { link = try await services.mail.link(for: target.transfer, kind: target.kind, in: hangout) } catch { self.error = error }
        }
    }

    private func email(_ target: PaymentTarget) {
        if let person = services.mail.recipient(of: target.transfer, in: hangout), person.email == nil {
            emailText = ""
            needsEmail = EmailTarget(payment: target, person: person)
            return
        }
        Task {
            sending.insert(target.id)
            defer { sending.remove(target.id) }
            do { try await services.mail.ask(target.transfer, kind: target.kind, in: hangout) } catch { self.error = error }
        }
    }

    /// One tap for everyone who owes, has an address and hasn't been emailed.
    @ViewBuilder
    private func emailEveryone(_ transfers: [Transfer]) -> some View {
        let waiting = transfers.filter { transfer in
            guard services.mail.isConnected, let payer = hangout.person(transfer.from.rawValue) else { return false }
            return !payer.isMe && payer.email != nil && services.mail.request(for: transfer, kind: .settlement, in: hangout) == nil
        }
        if waiting.count > 1 {
            let names = waiting.compactMap { hangout.person($0.from.rawValue)?.name }.formatted(.list(type: .and))
            Button("Email all \(waiting.count)", systemImage: "envelope") { emailingEveryone = true }
                .buttonStyle(.receiptChip(isOn: true))
                .disabled(!sending.isEmpty)
                .confirmationDialog("Email \(names)?", isPresented: $emailingEveryone, titleVisibility: .visible) {
                    Button("Send \(waiting.count) emails") {
                        for transfer in waiting { email(PaymentTarget(transfer: transfer, kind: .settlement)) }
                    }
                } message: {
                    Text("Each person gets what they owe, a button to say they've paid, and up to three reminders.")
                }
                .receiptRow()
        }
    }

    private func markPaid(_ transfer: Transfer, kind: Payment.Kind, formatter: MoneyFormatter) {
        // A second press on a row that's on its way out would count it twice.
        guard services.hangouts.isOpen(transfer, kind: kind, in: hangout) else { return }
        do {
            let payment = try services.hangouts.checkOff(transfer, kind: kind, in: hangout)
            let message = TransferLabel.spoken(from: transfer.from.rawValue, to: transfer.to.rawValue, amount: transfer.amount,
                                               hangout: hangout, formatter: formatter, done: true)
            justPaid = JustPaid(payment: payment, message: message)
            ticked = payment.id
            if (try? services.hangouts.calculate(hangout).get())?.transfers.isEmpty == true { timesAllSquare += 1 }
            Task {
                try? await Task.sleep(for: .seconds(1.6))
                if ticked == payment.id { ticked = nil }
            }
            AccessibilityNotification.Announcement(message).post()
        } catch {
            self.error = error
        }
    }

    private func undo(_ payment: Payment) {
        if justPaid?.payment.id == payment.id { justPaid = nil }
        do { try services.hangouts.undo(payment) } catch { self.error = error }
    }
}

/// "Rafi · Pays you · 400", or a recorded payment with how and when.
struct TransferLabel: View {
    let from: UUID
    let to: UUID
    let amount: Money
    let hangout: Hangout
    let formatter: MoneyFormatter
    var paidSoFar: Money = .zero
    var payment: Payment?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            LeaderRow {
                Text("\(payerName) → \(receiverName)")
                    .font(Theme.Font.headline)
                    .strikethrough(payment != nil)
                    .foregroundStyle(payment == nil ? Theme.Color.textPrimary : Theme.Color.textSecondary)
                    .lineLimit(1)
            } value: {
                AmountText(money: amount, formatter: formatter, tone: payment == nil ? .neutral : .muted)
            }
            if let detail {
                ReceiptCaption(detail)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([Self.spoken(from: from, to: to, amount: amount, hangout: hangout, formatter: formatter,
                                         done: payment != nil), detail]
            .compactMap { $0 }.joined(separator: ", "))
    }

    /// "Rafi pays you ৳400", in words rather than an arrow.
    static func spoken(from: UUID, to: UUID, amount: Money, hangout: Hangout, formatter: MoneyFormatter,
                       done: Bool = false) -> String {
        let payer = hangout.person(from)?.displayName ?? String(localized: "Someone")
        let receiver = hangout.person(to)
        let receiverName = receiver?.isMe == true ? String(localized: "you") : (receiver?.name ?? String(localized: "someone"))
        return SpokenText.transfer(from: payer, to: receiverName, amount: amount, formatter: formatter, done: done)
    }

    private var payerName: String {
        hangout.person(from)?.displayName ?? String(localized: "Someone")
    }

    private var receiverName: String {
        let receiver = hangout.person(to)
        return receiver?.isMe == true ? String(localized: "you") : (receiver?.name ?? String(localized: "someone"))
    }

    private var detail: String? {
        if let payment {
            var parts = [String(localized: "Paid"), payment.paidAt.formatted(.dateTime.day().month(.abbreviated))]
            if payment.kind == .iou { parts.append(String(localized: "IOU")) }
            if let method = payment.method { parts.append(method) }
            if let note = payment.note { parts.append(note) }
            return parts.joined(separator: " · ")
        }
        if paidSoFar.isPositive {
            return String(localized: "\(formatter.string(paidSoFar)) paid · \(formatter.string(amount)) left")
        }
        return nil
    }
}
