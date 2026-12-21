import SwiftUI

struct HangoutsView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "No hangouts yet",
                systemImage: "fork.knife",
                description: Text("Start one when you're out with friends.")
            )
            .navigationTitle("Hangouts")
        }
    }
}

#Preview {
    HangoutsView()
}
