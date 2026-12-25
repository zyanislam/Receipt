import SwiftUI

extension Binding {
    /// One thing in a list, found by what it is and not by where it is.
    ///
    /// A field that's being typed in asks for its text once more when it closes. If its row has just left the list,
    /// `$list[index]` crashes there, or answers with the neighbour's text. This one answers with what it last knew.
    @MainActor
    func following<Element: Identifiable & Sendable>(_ last: Element) -> Binding<Element> where Value == [Element], Element.ID: Sendable {
        Binding<Element>(
            get: { wrappedValue.first { $0.id == last.id } ?? last },
            set: { new in
                if let index = wrappedValue.firstIndex(where: { $0.id == last.id }) { wrappedValue[index] = new }
            }
        )
    }
}
