import Foundation
import Observation
import SplitKit
import SwiftData

/// One payment someone was asked about, as the email service keeps it.
struct PaymentRequest: Codable, Equatable, Identifiable, Sendable {
    enum State: String, Codable, Sendable {
        /// Asked, not paid yet.
        case open
        /// The payer says they've paid. Still owed until the receiver confirms.
        case claimed
        /// The receiver has it. Becomes a `Payment` here on the next refresh.
        case confirmed
    }

    var id: UUID
    var hangoutID: UUID
    var kind: String
    var amountMinor: Int64
    var payerID: UUID
    var receiverID: UUID
    var state: State
    /// Milliseconds since 1970. Nil when the last email hasn't gone out yet.
    var mailedAt: Double?
    var createdAt: Double?
    /// False when whoever acts next only has a link from you. Nil from an older service, which always emails.
    var canMail: Bool?

    var amount: Money { Money(minor: amountMinor) }
    var mailedDate: Date? { mailedAt.map { Date(timeIntervalSince1970: $0 / 1000) } }

    var createdDate: Date? { createdAt.map { Date(timeIntervalSince1970: $0 / 1000) } }

    func matches(_ transfer: Transfer, kind: Payment.Kind) -> Bool {
        samePeople(transfer, kind: kind) && transfer.amount == amount
    }

    func samePeople(_ transfer: Transfer, kind: Payment.Kind) -> Bool {
        self.kind == kind.rawValue && transfer.from.rawValue == payerID && transfer.to.rawValue == receiverID
    }
}

/// A page for a friend, or for everyone on a bill, for you to send however you like.
struct FriendLink: Equatable, Identifiable, Sendable {
    var url: URL
    var message: String
    var id: URL { url }
    /// Both, for pasting.
    var text: String { "\(message)\n\(url.absoluteString)" }
}

/// Emails friends about payments, and records the ones both sides agree on.
/// Only talks to the service you set up yourself (server/README.md); does nothing until it's connected.
@MainActor
@Observable
final class MailService {
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private(set) var connection: MailConnection?
    /// Requests nobody has finished yet.
    private(set) var requests: [PaymentRequest] = []
    /// Bills friends are picking their items from. See MailService+Picks.
    private(set) var asks: [BillAsk] = []
    /// When you last looked at a bill's answers, by its id.
    var looked: [String: Double] {
        didSet { defaults.set(looked, forKey: Keys.looked) }
    }
    /// Why the last refresh failed, if it did.
    private(set) var problem: MailError?

    var isConnected: Bool { connection != nil }
    /// Someone still has something to answer, so it's worth asking the service often.
    var isWaiting: Bool { !requests.isEmpty || !asks.isEmpty }

    /// What friends answered lately.
    let activity: ActivityLog
    /// Called with news you haven't seen, to show pop-ups.
    @ObservationIgnored var onNews: ([(activity: Activity, hangout: Hangout)]) -> Void = { _ in }
    @ObservationIgnored var onPicks: ([(news: PickNews, hangout: Hangout)]) -> Void = { _ in }
    /// The bill whose answers are on screen: they show up there, so they aren't news.
    @ObservationIgnored var lookingAt: UUID?

    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let hangouts: HangoutService
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let store: MailConnectionStore
    @ObservationIgnored let defaults: UserDefaults
    @ObservationIgnored private let transport: Transport
    @ObservationIgnored private var refreshing = false
    @ObservationIgnored private var refreshAgain = false

    init(context: ModelContext, hangouts: HangoutService, settings: AppSettings, store: MailConnectionStore,
         defaults: UserDefaults = .standard, transport: Transport? = nil) {
        self.context = context
        self.hangouts = hangouts
        self.settings = settings
        self.store = store
        self.defaults = defaults
        self.transport = transport ?? Self.network
        activity = ActivityLog(defaults: defaults)
        looked = defaults.dictionary(forKey: Keys.looked) as? [String: Double] ?? [:]
        connection = store.load()
        guard connection != nil else { return }
        requests = defaults.data(forKey: Keys.requests).flatMap { try? JSONDecoder().decode([PaymentRequest].self, from: $0) } ?? []
        asks = defaults.data(forKey: Keys.asks).flatMap { try? JSONDecoder().decode([BillAsk].self, from: $0) } ?? []
    }

    // MARK: Connecting

    /// Checks the code works before keeping it.
    func connect(code: String) async throws {
        guard let new = MailConnection(code: code) else { throw MailError.badCode }
        _ = try await call("GET", "", on: new)
        try store.save(new)
        connection = new
        await refresh()
    }

    /// Forgets the service on this iPhone. Links already emailed keep working.
    func disconnect() throws {
        try store.save(nil)
        connection = nil
        problem = nil
        keep([])
        keep(asks: [])
    }

    /// Deletes every request, bill, name and address from the service. Links already emailed stop working.
    func deleteEverythingOnline() async throws {
        // Payments confirmed since the last look would be lost otherwise.
        await refresh()
        if let problem { throw problem }
        _ = try await call("DELETE", "")
        keep([])
        keep(asks: [])
    }

    // MARK: Asking

    func request(for transfer: Transfer, kind: Payment.Kind, in hangout: Hangout) -> PaymentRequest? {
        requests.first { $0.hangoutID == hangout.id && $0.matches(transfer, kind: kind) }
    }

    /// Requests in this hangout where the payer says they've paid.
    func claims(in hangout: Hangout) -> [PaymentRequest] {
        requests.filter { $0.hangoutID == hangout.id && $0.state == .claimed }
    }

    /// Who has to get the first email: the payer, or the receiver when you're the one who paid.
    func recipient(of transfer: Transfer, in hangout: Hangout) -> Person? {
        let payer = hangout.person(transfer.from.rawValue)
        return payer?.isMe == true ? hangout.person(transfer.to.rawValue) : payer
    }

    /// Emails the payer to pay. When you're the payer, says you've paid and asks the receiver to confirm.
    /// Asking again about the same payment sends a reminder.
    func ask(_ transfer: Transfer, kind: Payment.Kind = .settlement, in hangout: Hangout) async throws {
        guard let payer = hangout.person(transfer.from.rawValue), let receiver = hangout.person(transfer.to.rawValue),
              let recipient = recipient(of: transfer, in: hangout), let me = try me() else { throw ServiceError.invalidPayment }
        guard me.name != PeopleService.defaultMyName else { throw MailError.yourName }

        if let existing = request(for: transfer, kind: kind, in: hangout) {
            if existing.state == .open && payer.isMe {
                // They said it hadn't arrived; you say again that you've paid.
                _ = try await call("POST", "/\(existing.id.uuidString)/claim")
            } else {
                try await remind(existing, in: hangout)
                return
            }
        } else {
            guard recipient.email != nil else { throw MailError.noEmail(name: recipient.displayName) }
            let body = newRequest(transfer, kind: kind, in: hangout, payer: payer, receiver: receiver, me: me)
            _ = try await call("PUT", "/\(UUID().uuidString)", body: JSONEncoder().encode(body), person: recipient.displayName)
        }
        await refresh()
    }

    /// The page of whoever acts next, to send yourself. Nobody is emailed, and no address is needed.
    func link(for transfer: Transfer, kind: Payment.Kind = .settlement, in hangout: Hangout) async throws -> FriendLink {
        guard let payer = hangout.person(transfer.from.rawValue), let receiver = hangout.person(transfer.to.rawValue),
              let me = try me() else { throw ServiceError.invalidPayment }
        guard me.name != PeopleService.defaultMyName else { throw MailError.yourName }

        let id: UUID
        if let existing = request(for: transfer, kind: kind, in: hangout) {
            id = existing.id
            // They said it hadn't arrived; you say again that you've paid.
            if existing.state == .open && payer.isMe { _ = try await call("POST", "/\(id.uuidString)/claim") }
        } else {
            id = UUID()
            var body = newRequest(transfer, kind: kind, in: hangout, payer: payer, receiver: receiver, me: me)
            // Whoever gets the link isn't emailed later either, unless you ask for that.
            if payer.isMe { body.receiverEmail = nil } else { body.payerEmail = nil }
            body.byLink = true
            _ = try await call("PUT", "/\(id.uuidString)", body: JSONEncoder().encode(body), forLink: true)
        }
        let url = try await pageURL(id)
        await refresh()
        let title = hangout.title, amount = hangout.formatter.string(transfer.amount)
        return FriendLink(url: url, message: payer.isMe
            ? String(localized: "Hi \(receiver.name), I've paid you \(amount) for \(title). Could you confirm it arrived?")
            : receiver.isMe
            ? String(localized: "Hi \(payer.name), your share of \(title) is \(amount). You can see it and mark it paid here:")
            : String(localized: "Hi \(payer.name), you owe \(receiver.name) \(amount) for \(title). You can see it and mark it paid here:"))
    }

    /// For a payment someone says they made: the receiver's page, to confirm it.
    func link(for claim: PaymentRequest, in hangout: Hangout) async throws -> FriendLink {
        guard let payer = hangout.person(claim.payerID), let receiver = hangout.person(claim.receiverID) else {
            throw ServiceError.invalidPayment
        }
        let url = try await pageURL(claim.id), amount = hangout.formatter.string(claim.amount)
        return FriendLink(url: url, message: payer.isMe
            ? String(localized: "Hi \(receiver.name), I've paid you \(amount) for \(hangout.title). Could you confirm it arrived?")
            : String(localized: "Hi \(receiver.name), \(payer.name) says they've paid you \(amount) for \(hangout.title). Could you confirm it arrived?"))
    }

    private func pageURL(_ id: UUID) async throws -> URL {
        let data = try await call("POST", "/\(id.uuidString)/link", forLink: true)
        guard let link = try? JSONDecoder().decode(Page.self, from: data).link else { throw MailError.server }
        return link
    }

    private func newRequest(_ transfer: Transfer, kind: Payment.Kind, in hangout: Hangout,
                            payer: Person, receiver: Person, me: Person) -> NewRequest {
        let instructions = settings.paymentInstructions.trimmingCharacters(in: .whitespacesAndNewlines)
        return NewRequest(
            hangoutID: hangout.id, hangoutTitle: String(hangout.title.prefix(200)), kind: kind.rawValue,
            amountMinor: transfer.amount.minor, amountText: hangout.formatter.string(transfer.amount),
            payerID: payer.id, payerName: String(payer.name.prefix(100)), payerEmail: payer.email,
            receiverID: receiver.id, receiverName: String(receiver.name.prefix(100)), receiverEmail: receiver.email,
            ownerName: String(me.name.prefix(100)), replyTo: me.email,
            instructions: receiver.isMe && !instructions.isEmpty ? instructions : nil,
            claimed: payer.isMe
        )
    }

    /// Emails whoever has to act next: the payer to pay, or the receiver to confirm.
    func remind(_ request: PaymentRequest, in hangout: Hangout) async throws {
        guard let next = hangout.person(request.state == .open ? request.payerID : request.receiverID) else {
            throw ServiceError.invalidPayment
        }
        guard let email = next.email else { throw MailError.noEmail(name: next.displayName) }
        // The service doesn't have the address if they only had a link until now.
        _ = try await call("POST", "/\(request.id.uuidString)/remind", body: JSONEncoder().encode(["email": email]),
                           person: next.displayName)
        await refresh()
    }

    // MARK: News

    /// Payments to you that friends say they made, waiting for your answer.
    var toConfirm: [(request: PaymentRequest, hangout: Hangout)] {
        requests.filter { $0.state == .claimed }.compactMap { request in
            guard let hangout = try? hangout(request.hangoutID), hangout.person(request.receiverID)?.isMe == true else { return nil }
            return (request, hangout)
        }
    }

    /// Recent news, without what `toConfirm` already shows or hangouts that were deleted.
    var updates: [(activity: Activity, hangout: Hangout)] {
        let waiting = Set(toConfirm.map(\.request.id))
        return activity.items.compactMap { item in
            guard !waiting.contains(item.requestID), let hangout = try? hangout(item.hangoutID) else { return nil }
            return (item, hangout)
        }
    }

    /// For the bell and the app icon: payments to confirm, and answers you haven't looked at.
    var newCount: Int { toConfirm.count + updates.filter { !$0.activity.isRead }.count + picks().filter { isNew($0.ask) }.count }

    // MARK: Answering in the app

    /// The money arrived: records the payment now, and tells the service.
    func confirm(_ request: PaymentRequest) async throws {
        try record(request)
        activity.markRead { $0.requestID == request.id }
        keep(requests.filter { $0.id != request.id })
        await refresh()
    }

    /// It didn't arrive: back to the payer, who is emailed if the service has their address.
    func reject(_ request: PaymentRequest) async throws {
        if request.id == Self.sampleID {
            removeSampleClaim()
            return
        }
        _ = try await call("POST", "/\(request.id.uuidString)/reject")
        await refresh()
    }

    // MARK: Sample

    /// The sample hangout's claim. The service never hears of it, so nobody is emailed.
    private static let sampleID = UUID(uuidString: "5A3B1E00-0000-4000-8000-000000000009")!

    func addSampleClaim(_ transfer: Transfer, in hangout: Hangout) {
        let claim = PaymentRequest(id: Self.sampleID, hangoutID: hangout.id, kind: Payment.Kind.settlement.rawValue,
                                   amountMinor: transfer.amount.minor, payerID: transfer.from.rawValue,
                                   receiverID: transfer.to.rawValue, state: .claimed)
        keep(requests.filter { $0.id != claim.id } + [claim])
        let news = Activity(.saysPaid, claim)
        activity.add([news])
        onNews([(news, hangout)])
    }

    func removeSampleClaim() {
        guard requests.contains(where: { $0.id == Self.sampleID }) else { return }
        keep(requests.filter { $0.id != Self.sampleID })
    }

    // MARK: Refreshing

    /// Gets answers from friends, records confirmed payments, and closes requests that no longer apply.
    func refresh() async {
        guard isConnected else { return }
        if refreshing {
            refreshAgain = true
            return
        }
        refreshing = true
        defer { refreshing = false }
        repeat {
            refreshAgain = false
            do {
                try await refreshOnce()
                problem = nil
            } catch {
                problem = isConnected ? (error as? MailError ?? .server) : nil
            }
        } while refreshAgain && isConnected
    }

    private func refreshOnce() async throws {
        let using = connection
        let data = try await call("GET", "")
        guard connection == using else { return }
        guard let answer = try? JSONDecoder().decode(List.self, from: data) else { throw MailError.server }
        let list = answer.requests

        let before = Dictionary(uniqueKeysWithValues: requests.map { ($0.id, $0.state) })
        var news: [(activity: Activity, hangout: Hangout)] = []
        var active: [PaymentRequest] = []
        // What to tell the service. Everything here is recorded first, so losing the connection loses nothing.
        var messages: [(PaymentRequest, [String])] = []
        for request in list {
            let hangout = try hangout(request.hangoutID)
            let isRecorded = (hangout?.payments ?? []).contains { $0.id == request.id }
            if isRecorded {
                messages.append((request, ["confirm", "recorded"]))
            } else if handled.contains(request.id) {
                // Recorded before, then undone here.
                messages.append((request, ["close", "recorded"]))
            } else if request.state == .confirmed {
                // Your own answers, from your own emails, aren't news.
                if try record(request), let hangout, hangout.person(request.receiverID)?.isMe != true {
                    news.append((Activity(.confirmed, request), hangout))
                }
                messages.append((request, ["recorded"]))
            } else if let hangout, stillApplies(request, in: hangout) {
                active.append(request)
                if request.state == .claimed, before[request.id] != .claimed, hangout.person(request.payerID)?.isMe != true {
                    news.append((Activity(.saysPaid, request), hangout))
                } else if request.state == .open, before[request.id] == .claimed, hangout.person(request.receiverID)?.isMe != true {
                    news.append((Activity(.notYet, request), hangout))
                }
            } else {
                messages.append((request, ["close"]))
            }
        }
        active += try requests.filter { $0.id == Self.sampleID }.filter { claim in
            try hangout(claim.hangoutID).map { stillApplies(claim, in: $0) } ?? false
        }
        keep(active)
        activity.add(news.map(\.activity))
        if !news.isEmpty { onNews(news) }
        // An older service doesn't mention bills.
        for id in try update(bills: answer.bills ?? []) { _ = try await call("POST", "/\(id.uuidString)/close", of: "bills") }
        for (request, actions) in messages {
            for action in actions { _ = try await call("POST", "/\(request.id.uuidString)/\(action)") }
        }
    }

    /// Adds the confirmed payment, unless you already marked the same one paid yourself. True if it was added.
    @discardableResult
    private func record(_ request: PaymentRequest) throws -> Bool {
        defer { handled.insert(request.id) }
        guard let hangout = try hangout(request.hangoutID),
              !(hangout.payments ?? []).contains(where: { $0.id == request.id }),
              !markedPaidByHand(request, in: hangout) else { return false }
        let members = Set(hangout.memberIDs)
        guard members.contains(request.payerID), members.contains(request.receiverID) else { return false }
        let receiver = hangout.person(request.receiverID)
        try hangouts.record(PaymentDraft(
            id: request.id, from: request.payerID, to: request.receiverID, amount: request.amount,
            kind: Payment.Kind(rawValue: request.kind) ?? .settlement,
            note: receiver?.isMe == true ? String(localized: "Confirmed by you") : String(localized: "Confirmed by \(receiver?.name ?? "")")
        ), in: hangout)
        return true
    }

    private func stillApplies(_ request: PaymentRequest, in hangout: Hangout) -> Bool {
        // A claim is about money that may have moved, so it stays until someone answers it.
        if request.state == .claimed { return !markedPaidByHand(request, in: hangout) }
        guard let owed = owed(in: hangout) else { return true }
        return owed.contains { request.matches($0.transfer, kind: $0.kind) }
    }

    /// True when there's a payment just like it here and the debt is gone.
    private func markedPaidByHand(_ request: PaymentRequest, in hangout: Hangout) -> Bool {
        guard let owed = owed(in: hangout) else { return false }
        let stillOwed = owed.contains { request.samePeople($0.transfer, kind: $0.kind) && $0.transfer.amount >= request.amount }
        return !stillOwed && (hangout.payments ?? []).contains {
            $0.fromID == request.payerID && $0.toID == request.receiverID && $0.amountMinor == request.amountMinor
                && $0.kindRaw == request.kind && !handled.contains($0.id)
        }
    }

    /// Nil when the hangout can't be calculated right now.
    private func owed(in hangout: Hangout) -> [(transfer: Transfer, kind: Payment.Kind)]? {
        guard let result = try? hangouts.calculate(hangout).get() else { return nil }
        return result.transfers.map { ($0, .settlement) } + result.ious.map { ($0, .iou) }
    }

    // MARK: Helpers

    private func hangout(_ id: UUID) throws -> Hangout? {
        var descriptor = FetchDescriptor<Hangout>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    func expense(_ id: UUID) throws -> Expense? {
        var descriptor = FetchDescriptor<Expense>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    func me() throws -> Person? {
        try context.fetch(FetchDescriptor<Person>(predicate: #Predicate { $0.isMe })).first
    }

    private func keep(_ new: [PaymentRequest]) {
        if requests != new { requests = new }
        defaults.set(try? JSONEncoder().encode(new), forKey: Keys.requests)
    }

    func keep(asks new: [BillAsk]) {
        if asks != new { asks = new }
        defaults.set(try? JSONEncoder().encode(new), forKey: Keys.asks)
    }

    /// Bills that are done here but may still be open online, because it couldn't be reached.
    var finished: Set<UUID> {
        get { Set((defaults.stringArray(forKey: Keys.finished) ?? []).compactMap(UUID.init)) }
        set { defaults.set(newValue.map(\.uuidString).sorted(), forKey: Keys.finished) }
    }

    /// Requests already turned into payments, so undoing one doesn't bring it back.
    private var handled: Set<UUID> {
        get { Set((defaults.stringArray(forKey: Keys.handled) ?? []).compactMap(UUID.init)) }
        set { defaults.set(newValue.map(\.uuidString).sorted(), forKey: Keys.handled) }
    }

    enum Keys {
        static let requests = "mail.requests"
        static let handled = "mail.handled"
        static let asks = "mail.bills"
        static let finished = "mail.bills.finished"
        static let looked = "mail.bills.looked"
        static let said = "mail.bills.said"
    }

    private struct List: Decodable {
        var requests: [PaymentRequest]
        var bills: [BillAsk]?
    }

    struct Page: Decodable {
        var link: URL
    }

    private struct NewRequest: Encodable {
        var hangoutID: UUID
        var hangoutTitle: String
        var kind: String
        var amountMinor: Int64
        var amountText: String
        var payerID: UUID
        var payerName: String
        var payerEmail: String?
        var receiverID: UUID
        var receiverName: String
        var receiverEmail: String?
        var ownerName: String
        var replyTo: String?
        var instructions: String?
        var claimed: Bool
        var byLink = false
    }

    func call(_ method: String, _ path: String, of kind: String = "requests", body: Data? = nil, on other: MailConnection? = nil,
              person: String = "", forLink: Bool = false) async throws -> Data {
        guard let connection = other ?? connection else { throw MailError.wrongKey }
        var request = URLRequest(url: connection.url.appending(path: "v1/\(kind)\(path)"))
        request.httpMethod = method
        request.setValue("Bearer \(connection.key)", forHTTPHeaderField: "Authorization")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let data: Data, response: URLResponse
        do { (data, response) = try await transport(request) } catch { throw MailError.offline }
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: return data
        // What a service from before links answers.
        case 400 where forLink, 404 where forLink: throw MailError.outdated
        case 401: throw MailError.wrongKey
        case 409: throw MailError.stopped(name: person)
        case 502: throw MailError.notSent
        default: throw MailError.server
        }
    }

    /// No cookies and nothing cached on disk.
    private static let network: Transport = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 25
        let session = URLSession(configuration: configuration)
        return { try await session.data(for: $0) }
    }()
}
