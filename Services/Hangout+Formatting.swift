import Foundation

extension Hangout {
    var formatter: MoneyFormatter { MoneyFormatter(currencyCode: currencyCode) }

    func person(_ id: UUID) -> Person? { orderedPeople.first { $0.id == id } }
}
