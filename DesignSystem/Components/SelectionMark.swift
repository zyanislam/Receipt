import SwiftUI

/// A round check mark for picking people and checking off payments.
struct SelectionMark: View {
    let isOn: Bool

    var body: some View {
        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
            .font(.system(size: Theme.Size.selectionMark))
            .foregroundStyle(isOn ? Theme.Color.accent : Theme.Color.textSecondary)
            .contentTransition(.symbolEffect(.replace))
            .accessibilityHidden(true)
    }
}

/// A full-width row that toggles a selection.
struct SelectableRow<Label: View>: View {
    let isOn: Bool
    let action: () -> Void
    @ViewBuilder var label: Label

    var body: some View {
        Button(action: action) {
            HStack {
                label
                Spacer()
                SelectionMark(isOn: isOn)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
