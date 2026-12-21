import Observation
import SwiftData

/// The services views use, shared through the environment.
@MainActor
@Observable
final class AppServices {
    let people: PeopleService
    let hangouts: HangoutService
    let ledger: LedgerService

    init(context: ModelContext) {
        people = PeopleService(context: context)
        hangouts = HangoutService(context: context)
        ledger = LedgerService(context: context, hangouts: hangouts)
        _ = try? people.ensureMe()
    }

    /// In-memory services for previews.
    static func preview(seed: (PeopleService, HangoutService) throws -> Void = { _, _ in }) -> (AppServices, ModelContainer) {
        let container = try! AppEnvironment.makeModelContainer(inMemory: true)
        let services = AppServices(context: container.mainContext)
        try? seed(services.people, services.hangouts)
        return (services, container)
    }
}
