import SwiftUI

struct PeopleView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "No people yet",
                systemImage: "person.2",
                description: Text("Friends you add appear here with what they owe.")
            )
            .navigationTitle("People")
        }
    }
}

#Preview {
    PeopleView()
}
