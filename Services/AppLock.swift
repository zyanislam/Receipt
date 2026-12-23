import Foundation
import LocalAuthentication
import Observation

/// Asks for Face ID (or Touch ID, or the iPhone's passcode) before showing anything.
/// It hides the app from someone holding an unlocked phone; it doesn't encrypt what's stored.
@MainActor
@Observable
final class AppLock {
    /// How long you can be away before it locks. Closing the app always locks it.
    enum Delay: Int, CaseIterable, Sendable {
        case none = 0, minute = 60, fiveMinutes = 300
    }

    enum Answer: Sendable {
        case yes, no
        /// This iPhone has no passcode, so there's nothing to ask for.
        case unavailable
    }

    typealias Ask = @MainActor (_ reason: String) async -> Answer

    private(set) var isOn: Bool
    private(set) var isLocked: Bool
    /// Whether the app is in front. False in the app switcher.
    private(set) var isActive = true
    /// One question per lock: after "no", only the button asks again.
    private(set) var shouldAsk: Bool
    var delay: Delay {
        didSet { defaults.set(delay.rawValue, forKey: Keys.delay) }
    }

    /// Hide everything: it's locked, or it's a picture in the app switcher.
    var isCovered: Bool { isOn && (isLocked || !isActive) }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let ask: Ask
    @ObservationIgnored private var leftAt: Date?
    @ObservationIgnored private var isAsking = false

    init(defaults: UserDefaults = .standard, ask: @escaping Ask = AppLock.system) {
        self.defaults = defaults
        self.ask = ask
        let isOn = defaults.bool(forKey: Keys.on)
        self.isOn = isOn
        isLocked = isOn
        shouldAsk = isOn
        delay = Delay(rawValue: defaults.integer(forKey: Keys.delay)) ?? .none
    }

    // MARK: Setting

    /// Both ways need an answer, so someone else can't switch it off, and it can't be switched on where it won't work.
    func set(_ on: Bool) async throws {
        guard on != isOn, !isAsking else { return }
        isAsking = true
        defer { isAsking = false }
        switch await ask(on ? String(localized: "Turn on the lock") : String(localized: "Turn off the lock")) {
        case .yes: break
        case .no: return
        case .unavailable: if on { throw LockError.noPasscode }
        }
        turn(on)
    }

    private func turn(_ on: Bool) {
        isOn = on
        isLocked = false
        shouldAsk = false
        defaults.set(on, forKey: Keys.on)
    }

    // MARK: Coming and going

    func becameInactive() { isActive = false }

    func left(now: Date = .now) {
        isActive = false
        if leftAt == nil { leftAt = now }
    }

    func returned(now: Date = .now) {
        isActive = true
        defer { leftAt = nil }
        guard isOn, !isLocked, let leftAt else { return }
        let away = now.timeIntervalSince(leftAt)
        // Less than nothing means the clock was turned back.
        if away >= Double(delay.rawValue) || away < 0 {
            isLocked = true
            shouldAsk = true
        }
    }

    func unlock() async {
        guard isLocked, !isAsking else { return }
        isAsking = true
        shouldAsk = false
        defer { isAsking = false }
        switch await ask(String(localized: "Unlock Receipt")) {
        case .yes: isLocked = false
        case .no: break
        // The passcode was removed from the iPhone, which needs the passcode. Staying locked would be for ever.
        case .unavailable: turn(false)
        }
    }

    // MARK: The system

    /// "Face ID", "Touch ID" or "passcode", whichever this iPhone uses.
    static var method: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        return switch context.biometryType {
        case .faceID: "Face ID"
        case .touchID: "Touch ID"
        default: String(localized: "passcode")
        }
    }

    /// Falls back to the iPhone's passcode, so a mask or a new face never locks you out.
    static let system: Ask = { reason in
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return error?.code == LAError.passcodeNotSet.rawValue ? .unavailable : .no
        }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) == true ? .yes : .no
    }

    private enum Keys {
        static let on = "lock.on"
        static let delay = "lock.delay"
    }
}

enum LockError: LocalizedError, Equatable {
    case noPasscode

    var errorDescription: String? {
        String(localized: "Set a passcode for this iPhone first, in the Settings app.")
    }
}
