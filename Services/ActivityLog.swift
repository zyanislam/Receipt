import Foundation
import Observation

/// Something a friend did from an email: said they paid, confirmed, or said it hasn't arrived.
struct Activity: Codable, Equatable, Identifiable, Sendable {
    enum Kind: String, Codable, Sendable {
        case saysPaid, confirmed, notYet
    }

    var id = UUID()
    var kind: Kind
    var requestID: UUID
    var hangoutID: UUID
    var payerID: UUID
    var receiverID: UUID
    var amountMinor: Int64
    var date = Date.now
    var isRead = false

    init(_ kind: Kind, _ request: PaymentRequest) {
        self.kind = kind
        requestID = request.id
        hangoutID = request.hangoutID
        payerID = request.payerID
        receiverID = request.receiverID
        amountMinor = request.amountMinor
    }

    /// "Rafi says they paid you ৳400".
    func text(in hangout: Hangout) -> String {
        let payer = hangout.person(payerID), receiver = hangout.person(receiverID)
        let payerName = payer?.name ?? String(localized: "Someone")
        let receiverName = receiver?.name ?? String(localized: "someone")
        let amount = hangout.formatter.string(.init(minor: amountMinor))
        switch kind {
        case .saysPaid:
            return receiver?.isMe == true
                ? String(localized: "\(payerName) says they paid you \(amount)")
                : String(localized: "\(payerName) says they paid \(receiverName) \(amount)")
        case .confirmed:
            return payer?.isMe == true
                ? String(localized: "\(receiverName) got your \(amount)")
                : String(localized: "\(receiverName) got \(amount) from \(payerName)")
        case .notYet:
            return payer?.isMe == true
                ? String(localized: "\(receiverName) hasn't got your \(amount) yet")
                : String(localized: "\(receiverName) hasn't got \(amount) from \(payerName) yet")
        }
    }
}

/// The latest news from friends, newest first. Ids and amounts only; names are looked up when shown.
@MainActor
@Observable
final class ActivityLog {
    static let limit = 50

    private(set) var items: [Activity]
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        items = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Activity].self, from: $0) } ?? []
    }

    func add(_ new: [Activity]) {
        guard !new.isEmpty else { return }
        save(Array((new + items).prefix(Self.limit)))
    }

    func markRead(where matches: (Activity) -> Bool = { _ in true }) {
        guard items.contains(where: { !$0.isRead && matches($0) }) else { return }
        save(items.map { item in
            var item = item
            if matches(item) { item.isRead = true }
            return item
        })
    }

    private func save(_ new: [Activity]) {
        items = new
        defaults.set(try? JSONEncoder().encode(new), forKey: Self.key)
    }

    private static let key = "mail.activity"
}
