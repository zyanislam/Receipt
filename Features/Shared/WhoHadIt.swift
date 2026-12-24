import SwiftUI

/// Chips for who had one item: everyone, or any of the members.
struct WhoHadIt: View {
    @Binding var selection: Set<UUID>
    let members: [Person]

    var body: some View {
        ChipRow {
            Button("Everyone") { selection = [] }
                .buttonStyle(.receiptChip(isOn: selection.isEmpty))
                .accessibilityAddTraits(selection.isEmpty ? .isSelected : [])
            ForEach(members) { person in
                let isOn = selection.contains(person.id)
                Button(person.displayName) {
                    if isOn { selection.remove(person.id) } else { selection.insert(person.id) }
                }
                .buttonStyle(.receiptChip(isOn: isOn))
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
}
