import SwiftUI

/// Everyone round the table with the bill in the middle: a ring goes round and stops at whoever pays.
struct WhoPaysView: View {
    @State var model: WhoPaysModel
    /// Starts a bill they pay.
    let addBill: (Person) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var round = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    ReceiptChoice(title: String(localized: "Pick by"), options: WhoPaysModel.Way.allCases, selection: $model.way) {
                        $0 == .luck ? String(localized: "Luck") : String(localized: "Whose turn")
                    }
                    .disabled(model.isPicking)
                    Text(model.note)
                        .receiptFooter()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentTransition(.opacity)
                    table
                        .frame(maxWidth: Theme.Size.table)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Theme.Space.l)
                    if model.people.count > 2 {
                        Text("Tap someone to leave them out.")
                            .receiptFooter()
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(Theme.Space.m)
            }
            .background(Theme.Color.background)
            .animation(.snappy, value: model.picked?.id)
            .animation(.snappy, value: model.sittingOut)
            .navigationTitle("Who's paying?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                ReceiptActionBar {
                    if let picked = model.picked {
                        if model.canPickAgain {
                            Button("Pick again") { round += 1 }
                                .buttonStyle(.receiptOutline)
                        }
                        Button("Add the bill") {
                            addBill(picked)
                            dismiss()
                        }
                        .buttonStyle(.receipt)
                    } else {
                        Button("Pick someone") { round += 1 }
                            .buttonStyle(.receipt)
                            .disabled(model.isPicking)
                    }
                }
            }
        }
        // Closing the page stops it.
        .task(id: round) {
            guard round > 0 else { return }
            await model.pick(pace: reduceMotion ? .zero : .milliseconds(55))
            if let spoken = model.spoken { AccessibilityNotification.Announcement(spoken).post() }
        }
        .sensoryFeedback(.selection, trigger: model.ringAt) { _, seat in seat != nil && model.isPicking }
        .sensoryFeedback(.success, trigger: model.picked?.id) { _, picked in picked != nil }
    }

    // MARK: The table

    /// Too many people, or letters too big, to sit in a circle.
    private var isGrid: Bool { typeSize.isAccessibilitySize || model.people.count > 10 }

    @ViewBuilder
    private var table: some View {
        if isGrid {
            VStack(spacing: Theme.Space.l) {
                bill
                LazyVGrid(columns: [GridItem(.adaptive(minimum: Theme.Size.profileColumn), spacing: Theme.Space.s, alignment: .top)],
                          spacing: Theme.Space.m) {
                    ForEach(model.people) { seat($0) }
                }
            }
        } else {
            RoundTable {
                bill
                ForEach(model.people) { seat($0) }
            }
        }
    }

    private var bill: some View {
        TornSlip {
            VStack(spacing: Theme.Space.xs) {
                Text(model.picked?.displayName ?? "?")
                    .font(Theme.Font.title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.opacity)
                Text(model.picked == nil ? "this bill" : model.picked?.isMe == true ? "pay this one" : "pays this one")
                    .font(Theme.Font.footnote)
                    .foregroundStyle(Theme.Color.slipSecondary)
            }
            .frame(maxWidth: .infinity)
        }
        .frame(width: isGrid ? nil : Theme.Size.tableBill)
    }

    private func seat(_ person: Person) -> some View {
        let isOut = model.sittingOut.contains(person.id)
        let hasRing = model.ringAt == person.id
        return Button { model.toggle(person) } label: {
            VStack(spacing: Theme.Space.s + Theme.Space.xs) {
                PersonAvatar(person: person, size: Theme.Size.seat)
                    .overlay {
                        Circle()
                            .strokeBorder(Theme.Color.textPrimary, lineWidth: Theme.Stroke.heavy)
                            .padding(-Theme.Space.xs - 2)
                            .opacity(hasRing ? 1 : 0)
                    }
                    .scaleEffect(model.picked?.id == person.id ? 1.12 : 1)
                Text(person.displayName)
                    .font(Theme.Font.chip)
                    .foregroundStyle(Theme.Color.textPrimary)
                    .strikethrough(isOut)
                    .lineLimit(isGrid ? 2 : 1)
            }
            .frame(maxWidth: Theme.Size.profileColumn)
            .opacity(isOut ? 0.35 : model.picked != nil && model.picked?.id != person.id ? 0.5 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(person.displayName)
        .accessibilityValue(isOut ? Text("Left out") : Text("Taking part"))
        .accessibilityHint(model.canToggle(person) ? isOut ? Text("Lets them take part") : Text("Leaves them out") : Text(verbatim: ""))
    }
}

/// Puts the first thing in the middle, and seats the rest evenly round it from the top.
private struct RoundTable: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: Theme.Size.table, height: 0)).width
        // A crowd gets a longer table, or the seats bump into each other.
        return CGSize(width: width, height: width * (subviews.count > 7 ? 1.35 : 1.05))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let middle = subviews.first else { return }
        middle.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: .unspecified)
        let seats = subviews.dropFirst()
        let largest = seats.map { $0.sizeThatFits(.unspecified) }.reduce(CGSize.zero) {
            CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height))
        }
        // An oval that leaves room for the widest name and the tallest seat.
        let across = (bounds.width - largest.width) / 2, down = (bounds.height - largest.height) / 2
        for (index, seat) in seats.enumerated() {
            let angle = -Double.pi / 2 + Double(index) / Double(seats.count) * 2 * .pi
            seat.place(at: CGPoint(x: bounds.midX + cos(angle) * across, y: bounds.midY + sin(angle) * down),
                       anchor: .center, proposal: .unspecified)
        }
    }
}
