import Foundation
import Testing
@testable import Receipt

@MainActor
@Suite("Lock")
final class AppLockTests {
    private let defaults = UserDefaults(suiteName: "receipt.lock.\(UUID().uuidString)")!
    private var answer = AppLock.Answer.yes
    private var asked = 0

    private func lock() -> AppLock {
        AppLock(defaults: defaults) { [unowned self] _ in
            asked += 1
            return answer
        }
    }

    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func turningItOnAndOffNeedsAnAnswer() async throws {
        let lock = lock()
        #expect(!lock.isOn && !lock.isCovered)
        answer = .no
        try await lock.set(true)
        #expect(!lock.isOn)
        answer = .unavailable
        await #expect(throws: LockError.noPasscode) { try await lock.set(true) }
        #expect(!lock.isOn)
        answer = .yes
        try await lock.set(true)
        #expect(lock.isOn && !lock.isLocked, "you're already in")
        answer = .no
        try await lock.set(false)
        #expect(lock.isOn, "someone else can't switch it off")
    }

    @Test func openingTheAppAsksOnce() async throws {
        try await lock().set(true)
        asked = 0
        let lock = lock()
        #expect(lock.isLocked && lock.isCovered && lock.shouldAsk)
        answer = .no
        await lock.unlock()
        #expect(lock.isLocked)
        #expect(!lock.shouldAsk, "no asking again and again")
        answer = .yes
        await lock.unlock()
        #expect(!lock.isLocked && !lock.isCovered)
        await lock.unlock()
        #expect(asked == 2)
    }

    @Test func itLocksAfterTheTimeYouChose() async throws {
        let lock = lock()
        try await lock.set(true)
        lock.left(now: start)
        #expect(lock.isCovered && !lock.isLocked, "hidden in the app switcher straight away")
        lock.returned(now: start)
        #expect(lock.isLocked, "no delay is the default")
        await lock.unlock()

        lock.delay = .minute
        lock.left(now: start)
        lock.returned(now: start + 59)
        #expect(!lock.isLocked && !lock.isCovered)
        lock.left(now: start)
        lock.left(now: start + 50)
        lock.returned(now: start + 60)
        #expect(lock.isLocked, "counted from when you first left")
        await lock.unlock()
        lock.left(now: start)
        lock.returned(now: start - 3600)
        #expect(lock.isLocked, "turning the clock back doesn't help")
        #expect(self.lock().delay == .minute)
    }

    @Test func aGlanceAtControlCentreHidesButDoesNotLock() async throws {
        let lock = lock()
        try await lock.set(true)
        lock.becameInactive()
        #expect(lock.isCovered)
        lock.returned(now: start)
        #expect(!lock.isCovered)
    }

    @Test func neverLockedOutForGood() async throws {
        try await lock().set(true)
        let lock = lock()
        answer = .unavailable
        await lock.unlock()
        #expect(!lock.isLocked)
        #expect(!lock.isOn, "with no passcode there's nothing to lock with")
    }

    @Test func offMeansNothingIsHidden() {
        let lock = lock()
        lock.left(now: start)
        #expect(!lock.isCovered)
        lock.returned(now: start + 9999)
        #expect(!lock.isLocked)
        #expect(asked == 0)
    }
}
