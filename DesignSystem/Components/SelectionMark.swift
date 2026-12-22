import SwiftUI

/// A check box: ticked, part done, or empty.
struct SelectionMark: View {
    enum State {
        case off, partial, on
    }

    let state: State

    @ScaledMetric(relativeTo: .body) private var width = Theme.Size.selectionMark

    init(isOn: Bool) { state = isOn ? .on : .off }
    init(state: State) { self.state = state }

    var body: some View {
        Image(systemName: symbol)
            .font(Theme.Font.checkBox)
            .foregroundStyle(state == .off ? Theme.Color.textSecondary : Theme.Color.accent)
            .frame(minWidth: width, alignment: .leading)
            .contentTransition(.symbolEffect(.replace))
            .animation(.snappy, value: state)
            .accessibilityHidden(true)
    }

    private var symbol: String {
        switch state {
        case .off: "square"
        case .partial: "minus.square.fill"
        case .on: "checkmark.square.fill"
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
        .sensoryFeedback(.selection, trigger: isOn)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
