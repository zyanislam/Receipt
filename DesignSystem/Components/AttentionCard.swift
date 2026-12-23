import SwiftUI

/// The one loud thing in the app: a solid blue card for something only you can answer.
/// Everything else is ink on paper, so use it for nothing less.
struct AttentionCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.Space.m + 4)
            .foregroundStyle(Theme.Color.onAttention)
            .background(Theme.Color.attention, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
    }
}

/// Full-size buttons on an `AttentionCard`: white, or outlined in white.
struct AttentionButtonStyle: ButtonStyle {
    var prominent = true
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.button)
        configuration.label
            .font(Theme.Font.button)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Theme.Space.s)
            .padding(.vertical, Theme.Space.s)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.button)
            .foregroundStyle(prominent ? Theme.Color.attention : Theme.Color.onAttention)
            .background { if prominent { shape.fill(Theme.Color.onAttention) } }
            .overlay { if !prominent { shape.strokeBorder(Theme.Color.onAttention, lineWidth: Theme.Stroke.button) } }
            .opacity(configuration.isPressed || !isEnabled ? 0.6 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
            .contentShape(shape)
    }
}
