import SwiftData
import SwiftUI

/// A row of saved groups. Tapping one selects everyone in it.
struct GroupPicker: View {
    /// People who can't be picked (already in the hangout).
    var excluding: Set<UUID> = []
    let onPick: ([Person]) -> Void

    @Query(sort: \FriendGroup.name) private var groups: [FriendGroup]

    var body: some View {
        if !groups.isEmpty {
            Section("Groups") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Space.s) {
                        ForEach(groups) { group in
                            let people = group.people.filter { !excluding.contains($0.id) }
                            Button {
                                onPick(people)
                            } label: {
                                Label(group.name, systemImage: "person.3")
                            }
                            .buttonStyle(.bordered)
                            .disabled(people.isEmpty)
                            .accessibilityHint("Selects \(people.map(\.displayName).formatted(.list(type: .and)))")
                        }
                    }
                }
            }
        }
    }
}
