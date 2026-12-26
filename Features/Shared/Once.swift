/// Saves once. A page's buttons still work while it slides away, so a quick second press saved everything again:
/// two hangouts, or a payment counted twice (26 December 2026).
struct Once {
    private(set) var isDone = false

    /// Does it, unless it's been done. When it fails it can be tried again.
    mutating func run(_ work: () throws -> Void) rethrows {
        guard !isDone else { return }
        try work()
        isDone = true
    }
}
