import SwiftUI

/// "Rafi paid you ৳400 · Undo": confirms what just happened and offers a way back.
struct UndoBar: View {
    let message: String
    let undo: () -> Void

    var body: some View {
        AdaptiveRow(alignment: .center) {
            Label(message, systemImage: "checkmark.circle.fill")
                .font(Theme.Font.callout)
        } trailing: {
            Button("Undo", action: undo)
                .font(Theme.Font.button)
                .frame(minWidth: Theme.Size.tapTarget, minHeight: Theme.Size.tapTarget)
                .contentShape(Rectangle())
                .buttonStyle(.plain)
        }
        .foregroundStyle(Theme.Color.buttonText)
        .padding(.horizontal, Theme.Space.m)
        .background(Theme.Color.buttonFill, in: RoundedRectangle(cornerRadius: Theme.Radius.button))
        .padding(.horizontal, Theme.Space.m)
        .padding(.bottom, Theme.Space.xs)
    }
}

/// A rubber stamp across the receipt once nobody owes anything.
struct SettledStamp: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed = false

    var body: some View {
        Text("All square")
            .font(Theme.Font.amountLarge)
            .textCase(.uppercase)
            .foregroundStyle(Theme.Color.accent)
            .padding(.horizontal, Theme.Space.m)
            .padding(.vertical, Theme.Space.s)
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Radius.avatar)
                    .strokeBorder(Theme.Color.accent, lineWidth: Theme.Stroke.stamp)
            }
            .rotationEffect(.degrees(-6))
            .scaleEffect(landed || reduceMotion ? 1 : 1.8)
            .opacity(landed ? 1 : 0)
            .onAppear {
                withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.35, bounce: 0.3)) { landed = true }
            }
    }
}

/// One segment per person who owes, filled once they've paid.
struct PaidMeter: View {
    let paid: Int
    let owing: Int

    var body: some View {
        HStack(spacing: Theme.Space.xs) {
            ForEach(0..<max(owing, 0), id: \.self) { index in
                Capsule()
                    .fill(index < paid ? Theme.Color.accent : Theme.Color.track)
                    .frame(height: Theme.Size.meter)
            }
        }
        .accessibilityHidden(true)
    }
}
