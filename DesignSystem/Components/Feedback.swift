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

/// A rubber stamp coming down on the paper.
struct RubberStamp: View {
    let text: LocalizedStringKey
    var font = Theme.Font.amountLarge

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed = false

    var body: some View {
        Text(text)
            .font(font)
            .textCase(.uppercase)
            .foregroundStyle(Theme.Color.accent)
            .padding(.horizontal, Theme.Space.m)
            .padding(.vertical, Theme.Space.xs + 2)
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

/// Once nobody owes anything.
struct SettledStamp: View {
    var body: some View { RubberStamp(text: "All square") }
}

extension View {
    /// Stamps PAID over a row whose debt was just paid. The row fades a little, so the stamp can be read.
    func paidStamp(_ isOn: Bool) -> some View {
        opacity(isOn ? 0.25 : 1)
            .overlay {
                if isOn {
                    RubberStamp(text: "Paid")
                        .transition(.opacity)
                        .accessibilityHidden(true)
                }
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
