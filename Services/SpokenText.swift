import Foundation
import SplitKit

/// What VoiceOver says where the screen relies on signs, colours, arrows or `[x]` boxes.
enum SpokenText {
    /// "You're owed ৳600", "You owe ৳600", or nil when you're square.
    static func yourNet(_ net: Money, _ formatter: MoneyFormatter) -> String? {
        if net.isPositive { return String(localized: "You're owed \(formatter.string(net))") }
        if net.isZero { return nil }
        return String(localized: "You owe \(formatter.string(-net))")
    }

    /// "Gets back ৳600", "Owes ৳600", or nil when square. For someone on a bill.
    static func memberNet(_ net: Money, _ formatter: MoneyFormatter) -> String? {
        if net.isPositive { return String(localized: "Gets back \(formatter.string(net))") }
        if net.isZero { return nil }
        return String(localized: "Owes \(formatter.string(-net))")
    }

    /// "1 of 3 paid".
    static func paidCount(paid: Int, of owing: Int) -> String {
        String(localized: "\(paid) of \(owing) paid")
    }

    /// "Rafi pays you ৳400", or "Rafi paid you ৳400" once it's recorded.
    static func transfer(from payer: String, to receiver: String, amount: Money,
                         formatter: MoneyFormatter, done: Bool = false) -> String {
        done
            ? String(localized: "\(payer) paid \(receiver) \(formatter.string(amount))")
            : String(localized: "\(payer) pays \(receiver) \(formatter.string(amount))")
    }

    /// "৳100 paid, ৳300 left".
    static func partlyPaid(_ paid: Money, left: Money, formatter: MoneyFormatter) -> String {
        String(localized: "\(formatter.string(paid)) paid, \(formatter.string(left)) left")
    }

    /// "Received ৳300 of ৳900".
    static func received(_ progress: SettleProgress, formatter: MoneyFormatter) -> String {
        String(localized: "Received \(formatter.string(progress.received)) of \(formatter.string(progress.total))")
    }
}
