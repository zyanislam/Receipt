import Foundation

enum ServiceError: LocalizedError, Equatable {
    case emptyName
    case cannotArchiveMe
    case memberInUse(name: String)
    case invalidAmount
    case noParticipants
    case notEnoughPeople
    case invalidPayment
    case notAPhoto
    case photosDenied
    case currencyLocked
    case split(String)

    var errorDescription: String? {
        switch self {
        case .emptyName: String(localized: "Enter a name.")
        case .cannotArchiveMe: String(localized: "You can't archive yourself.")
        case .memberInUse(let name): String(localized: "\(name) is part of an expense or payment here, so they can't be removed.")
        case .invalidAmount: String(localized: "Enter an amount above zero.")
        case .noParticipants: String(localized: "Pick at least one person to share this.")
        case .notEnoughPeople: String(localized: "A hangout needs at least two people.")
        case .currencyLocked: String(localized: "The currency can't change once expenses or payments are in.")
        case .invalidPayment: String(localized: "A payment needs two different people from this hangout.")
        case .notAPhoto: String(localized: "That picture couldn't be opened. Try another one.")
        case .photosDenied: String(localized: "Receipt isn't allowed to add photos. You can change that in Settings, or tap Share and pick Save Image.")
        case .split(let message): message
        }
    }
}
