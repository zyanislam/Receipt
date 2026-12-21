import Foundation

enum ServiceError: LocalizedError, Equatable {
    case emptyName
    case cannotArchiveMe
    case memberInUse(name: String)
    case invalidAmount
    case noParticipants
    case notEnoughPeople
    case invalidPayment
    case split(String)

    var errorDescription: String? {
        switch self {
        case .emptyName: String(localized: "Enter a name.")
        case .cannotArchiveMe: String(localized: "You can't archive yourself.")
        case .memberInUse(let name): String(localized: "\(name) is part of an expense or payment here, so they can't be removed.")
        case .invalidAmount: String(localized: "Enter an amount above zero.")
        case .noParticipants: String(localized: "Pick at least one person to share this.")
        case .notEnoughPeople: String(localized: "A hangout needs at least two people.")
        case .invalidPayment: String(localized: "A payment needs two different people from this hangout.")
        case .split(let message): message
        }
    }
}
