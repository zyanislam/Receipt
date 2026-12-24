import Foundation

/// All the Home Screen widget ever knows: the two totals from the home page, already written out.
/// No names, no hangouts, and no amounts at all while the app's lock is on. Compiled into the app and the widget.
struct WidgetBalance: Codable, Equatable, Sendable {
    enum State: String, Codable, Sendable {
        /// No hangouts yet.
        case empty
        /// Nobody owes anything.
        case square
        case open
        /// The lock is on. The amounts aren't in the file either.
        case hidden
    }

    var state: State
    /// One line per currency. Empty when it's nothing.
    var owedToYou: [String] = []
    var youOwe: [String] = []

    static let kind = "balance"

    /// The folder the app shares with its widget. Nil where it isn't set up, such as in tests.
    static var folder: URL? {
        guard let id = Bundle.main.bundleIdentifier else { return nil }
        // The widget's own ID is the app's with ".Widget" after it.
        let app = id.hasSuffix(".Widget") ? String(id.dropLast(".Widget".count)) : id
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.\(app)")
    }

    static func read(from folder: URL) -> WidgetBalance? {
        guard let data = try? Data(contentsOf: file(in: folder)) else { return nil }
        return try? JSONDecoder().decode(WidgetBalance.self, from: data)
    }

    func write(to folder: URL) throws {
        try JSONEncoder().encode(self).write(to: Self.file(in: folder), options: .atomic)
    }

    private static func file(in folder: URL) -> URL { folder.appending(path: "balance.json") }
}
