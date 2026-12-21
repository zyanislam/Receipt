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
/// At accessibility text sizes the value goes under the label instead.
struct LeaderRow<Label: View, Value: View>: View {
    @ViewBuilder var label: Label
    @ViewBuilder var value: Value

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                label
                value
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        } else {
            leadered
        }
    }

    private var leadered: some View {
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

/// Leading content and trailing content on one line, pushed apart; at accessibility
/// text sizes the trailing content goes under the leading content.
struct AdaptiveRow<Leading: View, Trailing: View>: View {
    var alignment: VerticalAlignment = .firstTextBaseline
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                leading
                trailing
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: alignment, spacing: Theme.Space.s) {
                leading
                Spacer(minLength: Theme.Space.s)
                trailing
            }
        }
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

/// "STYLE [FEWEST] [DIRECT]": a short row of choices, the chosen one inked in.
struct ReceiptChoice<Value: Hashable>: View {
    let title: String
    let options: [Value]
    @Binding var selection: Value
    let label: (Value) -> String

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    ReceiptCaption(title)
                    HStack(spacing: Theme.Space.s + 2) { chips }
                }
            } else {
                HStack(spacing: Theme.Space.s + 2) {
                    ReceiptCaption(title)
                    chips
                    Spacer(minLength: 0)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    @ViewBuilder
    private var chips: some View {
        ForEach(options, id: \.self) { option in
            let isOn = option == selection
            Button { selection = option } label: {
                Text(label(option))
                    .font(Theme.Font.label)
                    .tracking(Theme.Tracking.label)
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .padding(.horizontal, Theme.Space.s + 2)
                    .frame(minHeight: Theme.Size.chip)
                    .foregroundStyle(isOn ? Theme.Color.buttonText : Theme.Color.textPrimary)
                    .background {
                        RoundedRectangle(cornerRadius: Theme.Radius.chip)
                            .fill(isOn ? Theme.Color.buttonFill : Theme.Color.background)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: Theme.Radius.chip)
                            .strokeBorder(isOn ? Theme.Color.textPrimary : Theme.Color.separator,
                                          lineWidth: Theme.Stroke.button)
                    }
                    .frame(minHeight: Theme.Size.tapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isOn ? .isSelected : [])
        }
    }
}

/// Progress as a row of cells, like a till's paper meter.
struct ReceiptProgress: View {
    /// 0...1
    let fraction: Double

    @ScaledMetric(relativeTo: .caption) private var cellHeight = Theme.Size.progressCell

    var body: some View {
        let filled = Int((min(max(fraction, 0), 1) * Double(Theme.Size.progressCells)).rounded())
        HStack(spacing: 3) {
            ForEach(0..<Theme.Size.progressCells, id: \.self) { index in
                Rectangle()
                    .fill(index < filled ? Theme.Color.accent : Theme.Color.track)
                    .frame(height: cellHeight)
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
        ReceiptButtonBody(configuration: configuration, prominent: prominent)
    }
}

private struct ReceiptButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let prominent: Bool

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        configuration.label
            .font(Theme.Font.button)
            .tracking(Theme.Tracking.label)
            .textCase(.uppercase)
            .multilineTextAlignment(.center)
            .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
            .minimumScaleFactor(typeSize.isAccessibilitySize ? 1 : 0.8)
            .padding(.horizontal, Theme.Space.s)
            .padding(.vertical, typeSize.isAccessibilitySize ? Theme.Space.s : 0)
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
/// At accessibility text sizes the buttons stack.
struct ReceiptActionBar<Content: View>: View {
    @ViewBuilder var content: Content

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Theme.Space.s))
            : AnyLayout(HStackLayout(spacing: Theme.Space.s + 2))
        layout { content }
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
