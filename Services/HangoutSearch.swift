import Foundation

/// Filtering the hangouts list.
@MainActor
enum HangoutSearch {
    /// True when the title or anyone's name contains the query (ignoring case and accents).
    static func matches(_ hangout: Hangout, query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        let haystack = [hangout.title, hangout.note ?? ""] + hangout.orderedPeople.flatMap { [$0.name, $0.displayName] }
        return haystack.contains { $0.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
}
