import SwiftUI

/// A typed check box: `[x]` done, `[/]` part done, `[ ]` not yet.
struct SelectionMark: View {
    enum State {
        case off, partial, on
    }

    let state: State

    init(isOn: Bool) { state = isOn ? .on : .off }
    init(state: State) { self.state = state }

    var body: some View {
        Text(glyph)
            .font(Theme.Font.checkBox)
            .foregroundStyle(state == .off ? Theme.Color.textPrimary : Theme.Color.accent)
            .frame(minWidth: Theme.Size.selectionMark, alignment: .leading)
            .contentTransition(.opacity)
            .animation(.snappy, value: state)
            .accessibilityHidden(true)
    }

    private var glyph: String {
        switch state {
        case .off: "[ ]"
        case .partial: "[/]"
        case .on: "[x]"
        }
    }
}

/// A full-width row that toggles a selection.
struct SelectableRow<Label: View>: View {
    let isOn: Bool
    let action: () -> Void
    @ViewBuilder var label: Label

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Space.s) {
                SelectionMark(isOn: isOn)
                label
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
