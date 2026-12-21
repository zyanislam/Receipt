import SwiftUI

extension View {
    /// Shows an alert while `error` is set, then clears it.
    func errorAlert(_ error: Binding<Error?>) -> some View {
        alert(
            "Something went wrong",
            isPresented: Binding(get: { error.wrappedValue != nil }, set: { if !$0 { error.wrappedValue = nil } }),
            presenting: error.wrappedValue
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { error in
            Text(error.localizedDescription)
        }
    }
}

extension Hangout {
    var formatter: MoneyFormatter { MoneyFormatter(currencyCode: currencyCode) }

    func person(_ id: UUID) -> Person? { orderedPeople.first { $0.id == id } }
}
