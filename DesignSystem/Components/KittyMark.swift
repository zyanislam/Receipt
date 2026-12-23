import SwiftUI

/// Receipt's mark: a printed asterisk with one arm pulled away, for the friend who pays differently.
/// Drawn by scripts/render-mark.swift.
struct KittyMark: View {
    var size: CGFloat = Theme.Size.navMark

    var body: some View {
        Image("Mark")
            .resizable()
            .scaledToFit()
            .foregroundStyle(Theme.Color.textPrimary)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// The mark at the leading end of a root screen's navigation bar, with no button behind it.
struct KittyMarkToolbarItem: ToolbarContent {
    var body: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .topBarLeading) { KittyMark() }
                .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarLeading) { KittyMark() }
        }
    }
}

/// Starts exactly like the launch screen. Who made it appears under the mark, stays long enough to read,
/// then the mark turns a sixth of a turn and lifts away. A tap skips it.
struct SplashView: View {
    var onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsMaker = false
    @State private var leaving = false

    var body: some View {
        ZStack {
            Theme.Color.background
            Image("LaunchMark")
                .rotationEffect(.degrees(leaving && !reduceMotion ? 360 / 6 : 0))
                .scaleEffect(leaving && !reduceMotion ? 1.5 : 1)
                // Hangs under the mark without moving it, so nothing jumps after the launch screen.
                .overlay(alignment: .bottom) {
                    Text(verbatim: "Arizona")
                        .font(Theme.Font.amount)
                        .tracking(Theme.Tracking.maker)
                        .textCase(.uppercase)
                        .foregroundStyle(Theme.Color.textPrimary)
                        .fixedSize()
                        .offset(y: Theme.Space.xl + Theme.Space.l + (showsMaker || reduceMotion ? 0 : Theme.Space.s))
                        .opacity(showsMaker ? 1 : 0)
                }
        }
        .ignoresSafeArea()
        .opacity(leaving ? 0 : 1)
        .allowsHitTesting(!leaving)
        .onTapGesture(perform: leave)
        .accessibilityHidden(true)
        .task {
            withAnimation(.easeOut(duration: 0.5).delay(0.2)) { showsMaker = true }
            try? await Task.sleep(for: .seconds(1.9))
            leave()
        }
    }

    private func leave() {
        guard !leaving else { return }
        withAnimation(.easeIn(duration: reduceMotion ? 0.2 : 0.5)) {
            leaving = true
        } completion: {
            onFinish()
        }
    }
}

#Preview("Mark") {
    KittyMark(size: 96)
}
