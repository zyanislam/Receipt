import Foundation

/// What sort of outing it was, guessed from its title and expenses, for its picture on the home page.
enum HangoutKind: Int, CaseIterable {
    case food, coffee, drinks, movie, beach, trip, party, ride, music, sport, shopping, other

    var symbol: String {
        switch self {
        case .food: "fork.knife"
        case .coffee: "cup.and.saucer.fill"
        case .drinks: "wineglass.fill"
        case .movie: "popcorn.fill"
        case .beach: "beach.umbrella.fill"
        case .trip: "suitcase.rolling.fill"
        case .party: "birthday.cake.fill"
        case .ride: "car.fill"
        case .music: "music.note"
        case .sport: "figure.run"
        case .shopping: "bag.fill"
        case .other: "receipt.fill"
        }
    }

    /// Only for shared pictures; the app itself uses `symbol`.
    var emoji: String {
        switch self {
        case .food: "🍕"
        case .coffee: "☕️"
        case .drinks: "🍹"
        case .movie: "🍿"
        case .beach: "🏖️"
        case .trip: "🧳"
        case .party: "🎂"
        case .ride: "🚕"
        case .music: "🎤"
        case .sport: "🏆"
        case .shopping: "🛍️"
        case .other: "🎉"
        }
    }

    var name: String {
        switch self {
        case .food: String(localized: "Food")
        case .coffee: String(localized: "Coffee and sweets")
        case .drinks: String(localized: "Drinks")
        case .movie: String(localized: "Movies")
        case .beach: String(localized: "Beach")
        case .trip: String(localized: "Trips")
        case .party: String(localized: "Parties")
        case .ride: String(localized: "Rides")
        case .music: String(localized: "Music")
        case .sport: String(localized: "Sport")
        case .shopping: String(localized: "Shopping")
        case .other: String(localized: "Other")
        }
    }

    /// The title decides; the expenses only help when it says nothing ("Friday").
    init(title: String, expenses: [String] = []) {
        self = Self.match(title) ?? expenses.lazy.compactMap(Self.match).first ?? .other
    }

    /// Whole words only, so "Cox's Bazar" isn't a bar.
    private static func match(_ text: String) -> HangoutKind? {
        let words = Set(text.lowercased().split { !$0.isLetter }.map(String.init))
        return allCases.first { kind in !words.isDisjoint(with: kind.words) }
    }

    private var words: Set<String> {
        switch self {
        case .food: ["dinner", "lunch", "breakfast", "brunch", "food", "pizza", "burger", "bbq", "sushi", "restaurant", "iftar", "biryani", "eat", "picnic"]
        case .coffee: ["coffee", "tea", "cafe", "café", "cha", "dessert"]
        case .drinks: ["drinks", "drink", "bar", "pub", "beer", "wine", "cocktails"]
        case .movie: ["movie", "movies", "cinema", "film", "theatre", "theater"]
        case .beach: ["beach", "sea", "bazar", "island", "pool"]
        case .trip: ["trip", "tour", "travel", "weekend", "holiday", "vacation", "hotel", "camping", "resort", "cabin", "airbnb"]
        case .party: ["birthday", "party", "wedding", "anniversary", "bday"]
        case .ride: ["taxi", "cab", "uber", "pathao", "ride", "bus", "train", "fuel", "petrol"]
        case .music: ["concert", "gig", "music", "karaoke", "festival"]
        case .sport: ["football", "cricket", "game", "match", "bowling", "gym", "badminton", "futsal", "hike", "hiking"]
        case .shopping: ["shopping", "groceries", "market", "mall", "gift", "gifts"]
        case .other: []
        }
    }
}
