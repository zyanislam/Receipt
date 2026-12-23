import Foundation
import Observation
import SwiftData

/// Keeps copies of everything in a folder you chose, such as one in iCloud Drive. A new copy is made when the
/// app closes after something changed: one file a day, the last ten days kept.
@MainActor
@Observable
final class BackupService {
    /// Days of backups to keep.
    static let keeps = 10

    /// The chosen folder's name. Nil when backups are off.
    private(set) var folderName: String?
    private(set) var lastBackup: Date?
    /// Why the last try failed, if it did.
    private(set) var problem: String?
    private(set) var isWorking = false
    /// Something changed since the last backup.
    private(set) var hasChanges: Bool

    var isOn: Bool { folderName != nil }

    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let export: ExportService
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var observer: (any NSObjectProtocol)?

    init(context: ModelContext, export: ExportService, defaults: UserDefaults = .standard) {
        self.context = context
        self.export = export
        self.defaults = defaults
        folderName = defaults.string(forKey: Keys.name)
        lastBackup = defaults.object(forKey: Keys.date) as? Date
        problem = defaults.string(forKey: Keys.problem)
        hasChanges = defaults.bool(forKey: Keys.changed)
        observer = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: context, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?.noteChange() }
        }
    }

    isolated deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    /// True when backups are on but haven't worked for days, and there's something to lose.
    func needsAttention(now: Date = .now) -> Bool {
        guard isOn, problem != nil, hasChanges else { return false }
        return now.timeIntervalSince(lastBackup ?? .distantPast) > 3 * 86_400
    }

    private func noteChange() {
        guard !hasChanges else { return }
        hasChanges = true
        defaults.set(true, forKey: Keys.changed)
    }

    // MARK: Turning on and off

    /// Remembers the folder, and makes the first backup to prove it works. Keeps the old folder if it doesn't.
    func turnOn(folder: URL) async throws {
        let access = folder.startAccessingSecurityScopedResource()
        defer { if access { folder.stopAccessingSecurityScopedResource() } }
        let old = (defaults.data(forKey: Keys.bookmark), defaults.string(forKey: Keys.name))
        defaults.set(try folder.bookmarkData(), forKey: Keys.bookmark)
        setName(folder.lastPathComponent)
        do {
            try await backUp()
        } catch {
            defaults.set(old.0, forKey: Keys.bookmark)
            setName(old.1)
            setProblem(nil)
            throw error
        }
    }

    /// Stops making backups. The files already there stay.
    func turnOff() {
        defaults.removeObject(forKey: Keys.bookmark)
        setName(nil)
        setProblem(nil)
    }

    // MARK: Backing up

    /// For when the app closes: does nothing without a folder or a change, and remembers a problem instead of throwing it.
    func backUpIfNeeded() async {
        guard isOn, hasChanges, !isWorking else { return }
        try? await backUp()
    }

    func backUp(now: Date = .now) async throws {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            // After a reinstall the app is empty until you import. That must never take a good backup's place.
            guard try !isEmpty() else {
                setProblem(nil)
                return
            }
            let folder = try openFolder()
            // Changes made while this is being written belong to the next one.
            hasChanges = false
            let data = try export.json(now: now)
            try await Self.write(data, named: Self.fileName(for: now), to: folder, keeping: Self.keeps)
            defaults.set(false, forKey: Keys.changed)
            if hasChanges { defaults.set(true, forKey: Keys.changed) }
            lastBackup = now
            defaults.set(now, forKey: Keys.date)
            setProblem(nil)
        } catch {
            hasChanges = true
            defaults.set(true, forKey: Keys.changed)
            setProblem(error.localizedDescription)
            throw error
        }
    }

    private func isEmpty() throws -> Bool {
        let friends = try context.fetchCount(FetchDescriptor<Person>(predicate: #Predicate { !$0.isMe }))
        return try friends == 0 && context.fetchCount(FetchDescriptor<Hangout>()) == 0
    }

    private func openFolder() throws -> URL {
        guard let bookmark = defaults.data(forKey: Keys.bookmark) else { throw BackupError.folderGone }
        var isStale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &isStale) else { throw BackupError.folderGone }
        if isStale {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            if let fresh = try? url.bookmarkData() { defaults.set(fresh, forKey: Keys.bookmark) }
        }
        return url
    }

    // MARK: Files

    /// "Receipt backup 2026-12-23.json", in your own time zone.
    nonisolated static func fileName(for date: Date) -> String {
        let day = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return String(format: "Receipt backup %04d-%02d-%02d.json", day.year!, day.month!, day.day!)
    }

    /// Only files this app named are ever deleted.
    nonisolated static func isBackup(_ name: String) -> Bool {
        name.wholeMatch(of: /Receipt backup \d{4}-\d{2}-\d{2}\.json/) != nil
    }

    /// Off the main thread. Writes, reads it back to be sure, and only then clears out the oldest.
    private nonisolated static func write(_ data: Data, named name: String, to folder: URL, keeping count: Int) async throws {
        try await Task.detached(priority: .userInitiated) {
            let access = folder.startAccessingSecurityScopedResource()
            defer { if access { folder.stopAccessingSecurityScopedResource() } }
            var isFolder: ObjCBool = false
            guard FileManager.default.fileExists(atPath: folder.path(percentEncoded: false), isDirectory: &isFolder), isFolder.boolValue else {
                throw BackupError.folderGone
            }

            let file = folder.appending(path: name)
            var coordination: NSError?
            var result: Result<Void, Error> = .failure(BackupError.notWritten)
            NSFileCoordinator().coordinate(writingItemAt: file, options: .forReplacing, error: &coordination) { url in
                result = Result {
                    try data.write(to: url, options: .atomic)
                    guard try Data(contentsOf: url) == data else { throw BackupError.notWritten }
                }
            }
            if coordination != nil { throw BackupError.notWritten }
            do { try result.get() } catch { throw BackupError.notWritten }

            let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
            for old in names.filter(isBackup).sorted().dropLast(count) where old != name {
                try? FileManager.default.removeItem(at: folder.appending(path: old))
            }
        }.value
    }

    private func setName(_ name: String?) {
        folderName = name
        defaults.set(name, forKey: Keys.name)
    }

    private func setProblem(_ text: String?) {
        problem = text
        defaults.set(text, forKey: Keys.problem)
    }

    private enum Keys {
        static let bookmark = "backup.folder"
        static let name = "backup.folderName"
        static let date = "backup.date"
        static let problem = "backup.problem"
        static let changed = "backup.changed"
    }
}

enum BackupError: LocalizedError, Equatable {
    case folderGone, notWritten

    var errorDescription: String? {
        switch self {
        case .folderGone: String(localized: "The backup folder can't be found. Choose it again.")
        case .notWritten: String(localized: "The backup couldn't be saved. Check there's space in the folder you chose.")
        }
    }
}
