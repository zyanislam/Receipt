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

/// The dots between a label and its value.
struct LeaderLine: View {
    var color = Theme.Color.leader
    var dash = Theme.Stroke.dot

    var body: some View {
        HorizontalLine()
            .stroke(color, style: StrokeStyle(lineWidth: Theme.Stroke.rule, dash: dash))
            .frame(height: Theme.Stroke.rule)
            .frame(minWidth: Theme.Space.m)
            // Text gets the room first; the dots take what's left.
            .layoutPriority(-1)
            .alignmentGuide(.lastTextBaseline) { $0[.bottom] + 3 }
            .accessibilityHidden(true)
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
            LeaderLine()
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
                // Amounts keep their size; a long name wraps instead.
                trailing.layoutPriority(1)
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
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    @ViewBuilder
    private var chips: some View {
        ForEach(options, id: \.self) { option in
            let isOn = option == selection
            Button(label(option)) { selection = option }
            .buttonStyle(.receiptChip(isOn: isOn))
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

/// A small rounded button in a row: inked in when chosen or the main action, outlined otherwise.
struct ReceiptChipStyle: ButtonStyle {
    var isOn = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(CompactLabelStyle())
            .font(Theme.Font.chip)
            .lineLimit(1)
            .padding(.horizontal, Theme.Space.m - 2)
            .frame(minHeight: Theme.Size.chip)
            .foregroundStyle(isOn ? Theme.Color.buttonText : Theme.Color.textPrimary)
            .background {
                RoundedRectangle(cornerRadius: Theme.Radius.chip)
                    .fill(isOn ? Theme.Color.buttonFill : Theme.Color.background)
            }
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Radius.chip)
                    .strokeBorder(isOn ? Theme.Color.buttonFill : Theme.Color.separator, lineWidth: Theme.Stroke.rule)
            }
            .opacity(configuration.isPressed ? 0.6 : 1)
            .frame(minHeight: Theme.Size.tapTarget)
            .contentShape(Rectangle())
    }
}

/// Icon and words close together. Lists otherwise line icons up in a wide column.
struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Theme.Space.xs + 2) {
            configuration.icon
            configuration.title
        }
    }
}

/// Chips on one line that scrolls sideways when there are many.
struct ChipRow<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Theme.Space.s) { content }
        }
        .scrollClipDisabled()
    }
}

extension ButtonStyle where Self == ReceiptChipStyle {
    static func receiptChip(isOn: Bool = false) -> ReceiptChipStyle { ReceiptChipStyle(isOn: isOn) }
}

/// Full-width buttons: filled ink, or outlined. Disabled ones stay readable, so they can say what's missing.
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
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .labelStyle(CompactLabelStyle())
            .font(Theme.Font.button)
            .multilineTextAlignment(.center)
            .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
            .minimumScaleFactor(typeSize.isAccessibilitySize ? 1 : 0.8)
            .padding(.horizontal, Theme.Space.s)
            .padding(.vertical, typeSize.isAccessibilitySize ? Theme.Space.s : 0)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.button)
            .foregroundStyle(!isEnabled ? Theme.Color.textSecondary : prominent ? Theme.Color.buttonText : Theme.Color.textPrimary)
            .background {
                RoundedRectangle(cornerRadius: Theme.Radius.button)
                    .fill(prominent ? (isEnabled ? Theme.Color.buttonFill : Theme.Color.track) : Theme.Color.background)
            }
            .overlay {
                if !prominent {
                    RoundedRectangle(cornerRadius: Theme.Radius.button)
                        .strokeBorder(Theme.Color.textPrimary, lineWidth: Theme.Stroke.button)
                }
            }
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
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
    var background = Theme.Color.background
    @ViewBuilder var content: Content

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Theme.Space.s))
            : AnyLayout(HStackLayout(spacing: Theme.Space.s + 2))
        layout { content }
            .padding(.horizontal, Theme.Space.m)
            .padding(.vertical, Theme.Space.s)
            .background(background)
    }
}

extension View {
    /// A list printed on paper: no cards, no system separators.
    func receiptList(paper: Color = Theme.Color.background) -> some View {
        listStyle(.plain)
            .listRowSeparatorTint(Theme.Color.separator)
            .listSectionSeparator(.hidden)
            .scrollContentBackground(.hidden)
            .background(paper)
            .environment(\.receiptPaper, paper)
            .environment(\.defaultMinListRowHeight, 0)
    }

    /// A row of a receipt list, with a dashed rule under it.
    func receiptRow(rule: Bool = true, vertical: CGFloat = Theme.Space.s + 4, horizontal: CGFloat = Theme.Space.m) -> some View {
        listRowInsets(EdgeInsets(top: vertical, leading: horizontal, bottom: vertical, trailing: horizontal))
            .listRowSeparator(.hidden)
            .listRowBackground(ReceiptRowBackground(rule: rule))
    }

    /// A section header in monospaced capitals.
    func receiptHeader() -> some View {
        font(Theme.Font.label)
            .tracking(Theme.Tracking.label)
            .textCase(.uppercase)
            .foregroundStyle(Theme.Color.textSecondary)
    }

    /// An explanation in a receipt list. Make it a row: section footers get their own background on iOS 27.
    func receiptFooter() -> some View {
        font(Theme.Font.footnote)
            .foregroundStyle(Theme.Color.textSecondary)
    }

    /// Sheets and settings: native form controls on paper, in ink.
    func receiptForm() -> some View {
        scrollContentBackground(.hidden)
            .background(Theme.Color.surface)
            .fontDesign(.default)
            .tint(Theme.Color.accent)
    }
}

extension EnvironmentValues {
    /// What a receipt list is printed on. Rows match it.
    @Entry var receiptPaper = Theme.Color.background
}

private struct ReceiptRowBackground: View {
    let rule: Bool
    @Environment(\.receiptPaper) private var paper

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            if rule { DashedRule().padding(.horizontal, Theme.Space.m) }
        }
        .background(paper)
    }
}
