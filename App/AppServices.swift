import Foundation
import Observation
import SwiftData

/// The services views use, shared through the environment.
@MainActor
@Observable
final class AppServices {
    let people: PeopleService
    let hangouts: HangoutService
    let ledger: LedgerService
    let spending: SpendingService
    let year: YearService
    let settings: AppSettings
    let export: ExportService
    let importer: ImportService
    let mail: MailService
    let sample: SampleData
    let receipts: ReceiptService
    let backups: BackupService
    let lock: AppLock
    let widget: WidgetService
    let router = Router()

    init(context: ModelContext, settings: AppSettings = AppSettings(),
         mailStore: MailConnectionStore = .keychain, defaults: UserDefaults = .standard,
         widgetFolder: URL? = nil) {
        self.settings = settings
        people = PeopleService(context: context)
        hangouts = HangoutService(context: context, settings: settings)
        export = ExportService(context: context, hangouts: hangouts)
        importer = ImportService(context: context, people: people)
        ledger = LedgerService(context: context, hangouts: hangouts)
        spending = SpendingService(context: context, hangouts: hangouts)
        year = YearService(context: context, hangouts: hangouts)
        mail = MailService(context: context, hangouts: hangouts, settings: settings, store: mailStore, defaults: defaults)
        lock = AppLock(defaults: defaults)
        widget = WidgetService(context: context, ledger: ledger, lock: lock, folder: widgetFolder)
        backups = BackupService(context: context, export: export, defaults: defaults)
        receipts = ReceiptService(context: context, hangouts: hangouts)
        sample = SampleData(context: context, people: people, hangouts: hangouts, mail: mail)
        _ = try? people.ensureMe()
    }

    /// In-memory services for previews.
    static func preview(seed: (PeopleService, HangoutService) throws -> Void = { _, _ in }) -> (AppServices, ModelContainer) {
        let container = try! AppEnvironment.makeModelContainer(inMemory: true)
        let services = AppServices(context: container.mainContext, settings: .ephemeral(), mailStore: .inMemory(),
                                   defaults: UserDefaults(suiteName: "receipt.preview.\(UUID().uuidString)")!)
        try? seed(services.people, services.hangouts)
        return (services, container)
    }
}
