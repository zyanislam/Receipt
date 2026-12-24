import Foundation
import SplitKit
import SwiftData
import Testing
@testable import Receipt

@MainActor
@Suite("Automatic backups")
final class BackupTests {
    let store: ImportTests.Store
    let defaults = UserDefaults(suiteName: "receipt.backup.\(UUID().uuidString)")!
    let folder = FileManager.default.temporaryDirectory.appending(path: "Backups \(UUID().uuidString)")

    init() throws {
        store = try ImportTests.Store()
        try store.people.ensureMe()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    private func service() -> BackupService {
        BackupService(context: store.container.mainContext, export: store.export, defaults: defaults)
    }

    private var files: [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []).sorted()
    }

    private func day(_ number: Int) -> Date { Date(timeIntervalSince1970: 1_800_000_000 + Double(number) * 86_400) }

    @Test func aBackupCanBeRestored() async throws {
        let ana = try store.people.add(name: "Ana")
        try store.hangouts.create(title: "Dinner", date: .now, people: [store.people.ensureMe(), ana])
        let backups = service()
        #expect(!backups.isOn)
        try await backups.turnOn(folder: folder)
        #expect(backups.isOn)
        #expect(backups.lastBackup != nil)
        #expect(files == [BackupService.fileName(for: .now)])

        let phone = try ImportTests.Store()
        let data = try Data(contentsOf: folder.appending(path: files[0]))
        try phone.importer.restore(phone.importer.read(data), mode: .replace)
        #expect(try phone.container.mainContext.fetch(FetchDescriptor<Hangout>()).map(\.title) == ["Dinner"])
        #expect(service().folderName == backups.folderName, "remembered next time")
    }

    @Test func onlyBacksUpAfterAChange() async throws {
        try store.people.add(name: "Ana")
        let backups = service()
        try await backups.turnOn(folder: folder)
        #expect(!backups.hasChanges)
        let first = backups.lastBackup
        await backups.backUpIfNeeded()
        #expect(backups.lastBackup == first)

        try store.people.add(name: "Rafi")
        #expect(backups.hasChanges, "saving is noticed")
        #expect(service().hasChanges, "and remembered if the app is closed")
        await backups.backUpIfNeeded()
        #expect(backups.lastBackup != first)
        #expect(!backups.hasChanges)
        #expect(files.count == 1, "one file a day")
    }

    @Test func anEmptyAppNeverReplacesABackup() async throws {
        let good = folder.appending(path: BackupService.fileName(for: .now))
        try Data("the good one".utf8).write(to: good)
        let backups = service()
        try await backups.turnOn(folder: folder)
        try await backups.backUp()
        #expect(try Data(contentsOf: good) == Data("the good one".utf8))
        #expect(backups.lastBackup == nil)
    }

    @Test func keepsTheLastTenAndNothingElseIsTouched() async throws {
        try store.people.add(name: "Ana")
        try Data("mine".utf8).write(to: folder.appending(path: "Receipt backup.json"))
        try Data("mine".utf8).write(to: folder.appending(path: "Notes 2020-01-01.json"))
        let backups = service()
        try await backups.turnOn(folder: folder)
        try FileManager.default.removeItem(at: folder.appending(path: BackupService.fileName(for: .now)))
        for number in 0..<13 { try await backups.backUp(now: day(number)) }
        let kept = files.filter(BackupService.isBackup)
        #expect(kept == (3..<13).map { BackupService.fileName(for: day($0)) })
        #expect(files.count == 12, "your own files stay")
    }

    @Test func aMissingFolderIsReportedAndRecovers() async throws {
        try store.people.add(name: "Ana")
        let backups = service()
        try await backups.turnOn(folder: folder)
        try FileManager.default.removeItem(at: folder)
        try store.people.add(name: "Rafi")
        await backups.backUpIfNeeded()
        #expect(backups.problem != nil)
        #expect(backups.hasChanges, "it will try again")
        #expect(!backups.needsAttention(), "not worth a warning on the first day")
        #expect(backups.needsAttention(now: .now.addingTimeInterval(4 * 86_400)))

        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try await backups.turnOn(folder: folder)
        #expect(backups.problem == nil)
        #expect(!backups.needsAttention(now: .now.addingTimeInterval(4 * 86_400)))

        await #expect(throws: (any Error).self) { try await backups.turnOn(folder: folder.appending(path: "nowhere")) }
        #expect(backups.folderName == folder.lastPathComponent, "a bad choice keeps the old folder")
        backups.turnOff()
        #expect(!backups.isOn)
        #expect(files.count == 1, "turning off deletes nothing")
    }
}
