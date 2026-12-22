import Foundation
import SwiftData

extension KittySchemaV2 {
    /// A recorded payment. "Checked off" is never stored as a flag: a member is paid
    /// when their payments bring the computed balance to zero.
    @Model
    final class Payment {
        enum Kind: String, Sendable {
            case settlement, iou
        }

        var id: UUID = UUID()
        var fromID: UUID = UUID()
        var toID: UUID = UUID()
        var amountMinor: Int64 = 0
        var kindRaw: String = Kind.settlement.rawValue
        /// Free text: cash, bKash, bank…
        var method: String?
        var paidAt: Date = Date.now
        var note: String?

        var hangout: Hangout?

        var kind: Kind {
            get { Kind(rawValue: kindRaw) ?? .settlement }
            set { kindRaw = newValue.rawValue }
        }

        init(fromID: UUID, toID: UUID, amountMinor: Int64, kind: Kind = .settlement) {
            self.fromID = fromID
            self.toID = toID
            self.amountMinor = amountMinor
            self.kindRaw = kind.rawValue
        }
    }
}
