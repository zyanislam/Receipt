import SwiftUI

// The pieces of the Receipt look: rules, leaders, captions, buttons and screen styling.

/// A horizontal dashed rule.
struct DashedRule: View {
    var color = Theme.Color.separator

    var body: some View {
        HorizontalLine()
            .stroke(color, style: StrokeStyle(lineWidth: Theme.Stroke.rule, dash: Theme.Stroke.dash))
            .frame(height: Theme.Stroke.rule)
            .accessibilityHidden(true)
    }
}

/// The double rule above a total.
struct DoubleRule: View {
    var body: some View {
        VStack(spacing: 2) {
            Rectangle().frame(height: Theme.Stroke.rule)
            Rectangle().frame(height: Theme.Stroke.rule)
        }
        .foregroundStyle(Theme.Color.textPrimary)
        .accessibilityHidden(true)
    }
}

private struct HorizontalLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}

/// A label, a dotted leader, then a value: `Dinner ........ 5,200`.
struct LeaderRow<Label: View, Value: View>: View {
    @ViewBuilder var label: Label
    @ViewBuilder var value: Value

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: Theme.Space.s) {
            label
            HorizontalLine()
                .stroke(Theme.Color.leader, style: StrokeStyle(lineWidth: Theme.Stroke.rule, dash: Theme.Stroke.dot))
                .frame(height: Theme.Stroke.rule)
                .frame(minWidth: Theme.Space.m)
                .alignmentGuide(.lastTextBaseline) { $0[.bottom] + 3 }
                .accessibilityHidden(true)
            value
        }
        .accessibilityElement(children: .combine)
    }
}

/// Monospaced capitals in the secondary ink: section headers, dates, rule captions.
struct ReceiptCaption: View {
    let text: String
    var color = Theme.Color.textSecondary

    init(_ text: String, color: Color = Theme.Color.textSecondary) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text)
            .font(Theme.Font.label)
            .tracking(Theme.Tracking.label)
            .textCase(.uppercase)
            .foregroundStyle(color)
    }
}

/// Progress as a row of cells, like a till's paper meter.
struct ReceiptProgress: View {
    /// 0...1
    let fraction: Double

    var body: some View {
        let filled = Int((min(max(fraction, 0), 1) * Double(Theme.Size.progressCells)).rounded())
        HStack(spacing: 3) {
            ForEach(0..<Theme.Size.progressCells, id: \.self) { index in
                Rectangle()
                    .fill(index < filled ? Theme.Color.accent : Theme.Color.track)
                    .frame(height: Theme.Size.progressCell)
            }
        }
        .animation(.snappy, value: filled)
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue(Text(fraction, format: .percent.precision(.fractionLength(0))))
    }
}

/// Full-width monospaced buttons: filled ink, or outlined.
struct ReceiptButtonStyle: ButtonStyle {
    var prominent = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Font.button)
            .tracking(Theme.Tracking.label)
            .textCase(.uppercase)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.button)
            .foregroundStyle(prominent ? Theme.Color.buttonText : Theme.Color.textPrimary)
            .background {
                RoundedRectangle(cornerRadius: Theme.Radius.button)
                    .fill(prominent ? Theme.Color.buttonFill : Theme.Color.background)
            }
            .overlay {
                if !prominent {
                    RoundedRectangle(cornerRadius: Theme.Radius.button)
                        .strokeBorder(Theme.Color.textPrimary, lineWidth: Theme.Stroke.button)
                }
            }
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.button))
    }
}

extension ButtonStyle where Self == ReceiptButtonStyle {
    static var receipt: ReceiptButtonStyle { ReceiptButtonStyle() }
    static var receiptOutline: ReceiptButtonStyle { ReceiptButtonStyle(prominent: false) }
}

/// Buttons pinned to the bottom of a screen, on paper.
struct ReceiptActionBar<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: Theme.Space.s + 2) { content }
            .padding(.horizontal, Theme.Space.l)
            .padding(.top, Theme.Space.s)
            .padding(.bottom, Theme.Space.s)
            .background(Theme.Color.background)
    }
}

extension View {
    /// A list printed on paper: no cards, no system separators.
    func receiptList() -> some View {
        listStyle(.plain)
            .listRowSeparatorTint(Theme.Color.separator)
            .listSectionSeparator(.hidden)
            .scrollContentBackground(.hidden)
            .background(Theme.Color.background)
            .environment(\.defaultMinListRowHeight, 0)
    }

    /// A row of a receipt list, with a dashed rule under it.
    func receiptRow(rule: Bool = true) -> some View {
        listRowInsets(EdgeInsets(top: Theme.Space.s + 4, leading: Theme.Space.l,
                                 bottom: Theme.Space.s + 4, trailing: Theme.Space.l))
            .listRowSeparator(.hidden)
            .listRowBackground(
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    if rule { DashedRule().padding(.horizontal, Theme.Space.l) }
                }
                .background(Theme.Color.background)
            )
    }

    /// A section header in monospaced capitals.
    func receiptHeader() -> some View {
        font(Theme.Font.label)
            .tracking(Theme.Tracking.label)
            .textCase(.uppercase)
            .foregroundStyle(Theme.Color.textSecondary)
    }

    /// Sheets and settings: native form controls on paper, in ink.
    func receiptForm() -> some View {
        scrollContentBackground(.hidden)
            .background(Theme.Color.surface)
            .fontDesign(.default)
    }
}
