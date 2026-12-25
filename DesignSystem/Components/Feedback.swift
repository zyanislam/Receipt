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

/// A round tick that draws itself: somebody just paid, or nobody owes anything.
/// It's complete before and after the animation, so a missed animation never leaves a gap.
struct PaidTick: View {
    var size = Theme.Size.paidTick

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    private struct Drawing { var scale = 1.0, line = 1.0 }

    var body: some View {
        Color.clear
            .frame(width: size, height: size)
            .keyframeAnimator(initialValue: Drawing(), trigger: appeared) { space, drawing in
                space.overlay {
                    Circle()
                        .fill(Theme.Color.attention)
                        .overlay {
                            TickShape()
                                .trim(from: 0, to: drawing.line)
                                .stroke(Theme.Color.onAttention, style: StrokeStyle(lineWidth: size * 0.1, lineCap: .round, lineJoin: .round))
                        }
                        .scaleEffect(drawing.scale)
                }
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    MoveKeyframe(0.4)
                    SpringKeyframe(1, duration: 0.4, spring: .bouncy)
                }
                KeyframeTrack(\.line) {
                    MoveKeyframe(0)
                    LinearKeyframe(0, duration: 0.15)
                    CubicKeyframe(1, duration: 0.25)
                }
            }
            .onAppear { if !reduceMotion { appeared = true } }
            .accessibilityHidden(true)
    }
}

/// Drawn the way you'd write it: down, then up.
private struct TickShape: Shape {
    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y) }
        var path = Path()
        path.move(to: point(0.29, 0.52))
        path.addLine(to: point(0.44, 0.67))
        path.addLine(to: point(0.72, 0.36))
        return path
    }
}

/// Once nobody owes anything.
struct AllSquare: View {
    var body: some View {
        VStack(spacing: Theme.Space.m) {
            PaidTick(size: Theme.Size.paidTickLarge)
            Text("All square").font(Theme.Font.title)
        }
    }
}

extension View {
    /// Shows a tick over a row whose debt was just paid. The row fades a little, so the tick stands out.
    func paidTick(_ isOn: Bool) -> some View {
        opacity(isOn ? 0.25 : 1)
            .overlay {
                if isOn { PaidTick().transition(.opacity) }
            }
            .animation(.easeOut(duration: 0.25), value: isOn)
    }

    /// Bits of torn receipt fall over the screen each time `trigger` goes up: everyone has paid.
    func paperFall(_ trigger: Int) -> some View {
        overlay { PaperFall(trigger: trigger) }
    }
}

private struct PaperFall: View {
    let trigger: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start: Date?

    private static let seconds = 2.4
    private static let count = 46

    var body: some View {
        ZStack {
            if let start {
                TimelineView(.animation) { timeline in
                    Canvas { context, size in draw(context, size, timeline.date.timeIntervalSince(start)) }
                }
                .ignoresSafeArea()
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: trigger) {
            guard trigger > 0, !reduceMotion else { return }
            start = .now
            try? await Task.sleep(for: .seconds(Self.seconds))
            if !Task.isCancelled { start = nil }
        }
    }

    /// Each bit has its own place, speed and tumble, worked out from its number.
    private func draw(_ context: GraphicsContext, _ size: CGSize, _ time: TimeInterval) {
        let colors = [Theme.Color.textPrimary, Theme.Color.accent, Theme.Color.bit]
        for index in 0..<Self.count {
            // Scattered, but the same every time.
            func part(_ seed: Double) -> Double { abs(sin(Double(index + 1) * 12.9898 + seed * 78.233) * 43_758.5453).truncatingRemainder(dividingBy: 1) }
            let age = time - part(0.618) * 0.6
            guard age > 0 else { continue }
            let fall = age * (260 + part(0.377) * 260) + age * age * 160
            let sway = sin(age * 4 + part(0.271) * 6) * 16
            let side = Theme.Size.paperBit * (0.7 + part(0.533) * 0.8)
            var bit = context
            bit.opacity = min(1, max(0, (Self.seconds - time) / 0.5))
            bit.translateBy(x: part(0.755) * size.width + sway, y: fall - side * 2)
            bit.rotate(by: .degrees(part(0.149) * 360 + age * (90 + part(0.911) * 200)))
            // Turning over makes it thinner.
            bit.scaleBy(x: 1, y: max(0.2, abs(cos(age * 5 + part(0.443) * 6))))
            let rect = CGRect(x: -side / 2, y: -side * 0.7, width: side, height: side * 1.4)
            bit.fill(TornPaper(tooth: side / 6).path(in: rect), with: .color(colors[index % colors.count]))
        }
    }
}
