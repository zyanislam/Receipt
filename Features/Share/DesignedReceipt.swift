import SwiftUI
import UIKit

/// A hangout as a printed receipt, in one of the designs. Everything is a fixed size: it's a picture, not a screen.
struct DesignedReceipt: View {
    let card: ShareCard
    let design: ReceiptDesign

    var body: some View {
        paper
            .multilineTextAlignment(.leading)
            .frame(width: Theme.Size.shareCardWidth)
    }

    private var look: ReceiptLook { design.look }
    private var words: ReceiptDesign.Words {
        var words = design.words
        if let items = card.wording?.items { words.items = items }
        if let total = card.wording?.total { words.total = total }
        // "Thank you for tonight" is for one evening.
        if card.wording != nil && (design == .cherry || design == .pop) { words.goodbye = String(localized: "Same again next year?") }
        return words
    }
    private var people: String { card.peopleCount == 1 ? String(localized: "1 person") : String(localized: "\(card.peopleCount) people") }

    @ViewBuilder
    private var paper: some View {
        switch design {
        case .classic: slip(AnyShapeStyle(look.ink))
        case .midnight: slip(AnyShapeStyle(LinearGradient(colors: ReceiptLook.holo, startPoint: .leading, endPoint: .trailing)))
        case .bistro: bistro
        case .cherry: cherry
        case .ticket: ticket
        case .pop: pop
        case .diner: diner
        case .boarding: boarding
        case .arcade: arcade
        case .gazette: gazette
        }
    }

    // MARK: Classic and Midnight

    private func slip(_ heading: AnyShapeStyle) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack(spacing: Theme.Space.s) {
                mark(Theme.Size.navMark)
                label(card.wording?.above ?? String(localized: "Receipt"), look.ink)
            }
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(card.title).font(look.title).foregroundStyle(heading)
                if !card.subtitle.isEmpty { label(card.subtitle) }
            }
            LookRule(look: look)
            bill
            goodbye
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.l + Theme.Size.tornEdge)
        .background(look.paper, in: TornPaper())
    }

    // MARK: Bistro

    private var bistro: some View {
        VStack(spacing: Theme.Space.m) {
            VStack(spacing: Theme.Space.m) {
                VStack(spacing: Theme.Space.xs) {
                    Text(card.wording?.above ?? String(localized: "Thank you for coming to")).textCase(.uppercase).font(look.label).foregroundStyle(look.ink)
                    Text(card.title).font(look.title).tracking(-1).foregroundStyle(look.accent)
                    HStack {
                        LookRule(look: look)
                        if !card.subtitle.isEmpty { Text(card.subtitle).font(look.label).foregroundStyle(look.faint).fixedSize() }
                        LookRule(look: look)
                    }
                    Text(card.wording?.deck ?? words.goodbye).font(look.body.italic()).foregroundStyle(look.ink).padding(.top, Theme.Space.s)
                }
                .multilineTextAlignment(.center)
                table
                Slippy(paper: look.paper, ink: look.accent).frame(width: Theme.Size.mascot.width, height: Theme.Size.mascot.height)
            }
            .padding(Theme.Space.m)
            .overlay { Rectangle().strokeBorder(look.faint.opacity(0.5), lineWidth: Theme.Stroke.rule) }
            Barcode(digits: card.number, color: look.ink)
                .frame(width: Theme.Size.shareCardWidth / 2, height: Theme.Size.barcode * 0.8)
        }
        .padding(Theme.Space.m)
        .padding(.bottom, Theme.Space.m)
        .background(look.paper, in: TicketPiece(bottom: .teeth(Theme.Size.tornEdge)))
    }

    // MARK: Cherry

    private var cherry: some View {
        VStack(spacing: Theme.Space.m) {
            Text(card.date).font(look.label).frame(maxWidth: .infinity, alignment: .trailing)
            VStack(spacing: -Theme.Space.s) {
                Text(card.wording?.above.lowercased() ?? String(localized: "our")).font(ReceiptLook.script)
                Text(card.title).font(look.title).tracking(-1)
            }
            .multilineTextAlignment(.center)
            table
            Text(words.goodbye).font(look.strong).padding(.top, Theme.Space.s)
        }
        .foregroundStyle(look.ink)
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.l + Theme.Size.tornEdge)
        .background { Creases(paper: look.paper).clipShape(TornPaper(tooth: Theme.Size.tornEdge * 1.3)) }
    }

    /// Item and price between two lines, like a menu.
    private var table: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s + 2) {
            if !card.items.isEmpty {
                LookRule(look: look)
                HStack {
                    label(words.items, look.ink)
                    Spacer()
                    if card.wording == nil, card.items.contains(where: { !$0.amount.isEmpty && $0.amount != "✓" }) { label(String(localized: "Price"), look.ink) }
                }
                LookRule(look: look)
                rows(card.items)
            }
            LookRule(look: look)
            HStack(alignment: .lastTextBaseline) {
                Text(words.total).font(look.strong).foregroundStyle(look.ink)
                Spacer()
                Text(card.total).font(look.total).foregroundStyle(look.accent).lineLimit(1).minimumScaleFactor(0.5).fixedSize(horizontal: false, vertical: true)
            }
            sharesAndDebts
        }
    }

    // MARK: Ticket

    private var ticket: some View {
        VStack(spacing: -0.5) {
            VStack(spacing: Theme.Space.s) {
                Text(card.wording?.emoji ?? card.kind.emoji).font(ReceiptLook.emoji)
                Text(card.title).font(look.title).foregroundStyle(look.ink)
                Text(card.wording?.above ?? (card.isSettled ? words.settled : String(localized: "Thanks for coming!"))).font(look.body).foregroundStyle(look.faint)
            }
            .multilineTextAlignment(.center)
            .padding(Theme.Space.l)
            .frame(maxWidth: .infinity)
            .background(look.paper, in: TicketPiece(top: .round(Theme.Radius.card), bottom: .notch(Theme.Size.ticketNotch)))

            VStack(alignment: .leading, spacing: Theme.Space.m) {
                HStack(alignment: .top) {
                    fact(String(localized: "Date"), card.date)
                    Spacer()
                    fact(words.total, card.total)
                }
                fact(String(localized: "Guests"), people)
                if !card.items.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.Space.s) { rows(card.items) }
                        .padding(Theme.Space.m)
                        .background(ReceiptLook.ticketPanel, in: RoundedRectangle(cornerRadius: Theme.Radius.tile))
                }
                sharesAndDebts
            }
            .padding(Theme.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(look.paper, in: TicketPiece(top: .notch(Theme.Size.ticketNotch), bottom: .notch(Theme.Size.ticketNotch)))
            .overlay(alignment: .top) { LookRule(look: look).padding(.horizontal, Theme.Space.l) }

            code
                .padding(.vertical, Theme.Space.l)
                .padding(.horizontal, Theme.Space.xl + Theme.Space.m)
                .padding(.bottom, Theme.Space.s)
                .background(look.paper, in: TicketPiece(top: .notch(Theme.Size.ticketNotch), bottom: .punched(Theme.Size.punch)))
                .overlay(alignment: .top) { LookRule(look: look).padding(.horizontal, Theme.Space.l) }
        }
    }

    // MARK: Pop

    private var pop: some View {
        VStack(spacing: -0.5) {
            VStack(spacing: Theme.Space.l) {
                HStack(spacing: Theme.Space.s) {
                    mark(Theme.Size.navMark)
                    Text("receipt").font(look.strong)
                }
                VStack(spacing: Theme.Space.xs) {
                    Text(card.wording?.above ?? String(localized: "We survived")).font(look.title.weight(.regular))
                    Text(card.title).font(look.title)
                    if !card.subtitle.isEmpty { Text(card.subtitle).font(look.label).foregroundStyle(look.faint).padding(.top, Theme.Space.xs) }
                }
                .multilineTextAlignment(.center)
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    if !card.items.isEmpty { section(words.items) { rows(card.items) } }
                    HStack(alignment: .lastTextBaseline) {
                        Text(words.total).font(look.strong)
                        Spacer()
                        Text(card.total).font(look.total).lineLimit(1).minimumScaleFactor(0.5).fixedSize(horizontal: false, vertical: true)
                    }
                    sharesAndDebts
                }
            }
            .foregroundStyle(look.ink)
            .padding(Theme.Space.l)
            .padding(.top, Theme.Space.m)
            .frame(maxWidth: .infinity)
            .background(look.paper, in: TicketPiece(top: .punched(Theme.Size.punch), bottom: .notch(Theme.Size.ticketNotch)))

            VStack(spacing: 0) {
                // Pressed into the paper.
                Text("#\(card.number.prefix(6))")
                    .font(ReceiptLook.stamped)
                    .foregroundStyle(ReceiptLook.popShade.shadow(.inner(color: look.ink.opacity(0.35), radius: 1, x: 0, y: 1)))
                Text(words.goodbye).font(look.label).foregroundStyle(look.faint)
            }
            .padding(.top, Theme.Space.m)
            .padding(.bottom, Theme.Space.l + Theme.Space.s)
            .frame(maxWidth: .infinity)
            .background(look.paper, in: TicketPiece(top: .notch(Theme.Size.ticketNotch), bottom: .punched(Theme.Size.punch)))
        }
    }

    // MARK: Diner

    private var diner: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("Guest check").font(ReceiptLook.sign).foregroundStyle(look.accent)
                Spacer()
                Text("Nº \(card.number.prefix(6))").font(look.amount.monospacedDigit()).foregroundStyle(look.accent)
            }
            HStack(spacing: 0) {
                box(String(localized: "Date"), card.date)
                box(String(localized: "Guests"), "\(card.peopleCount)")
            }
            .border(look.faint, width: Theme.Stroke.rule)
            if let above = card.wording?.above { label(above) }
            Text(card.title).font(look.title).foregroundStyle(look.ink)
            bill
            Text(words.goodbye).font(ReceiptLook.sign).foregroundStyle(look.accent)
                .frame(maxWidth: .infinity)
        }
        .padding(Theme.Space.l)
        .background(look.paper, in: Rectangle())
    }

    private func box(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(look.label).foregroundStyle(look.faint)
            Text(value).font(look.body).foregroundStyle(look.ink).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, Theme.Space.s)
        .padding(.vertical, Theme.Space.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .border(look.faint, width: Theme.Stroke.rule / 2)
    }

    // MARK: Boarding

    private var boarding: some View {
        VStack(spacing: -0.5) {
            HStack {
                Text(card.wording?.above ?? String(localized: "Boarding pass")).font(look.strong)
                Spacer()
                mark(Theme.Size.navMark, look.paper)
            }
            .foregroundStyle(look.paper)
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.m)
            .background(look.accent, in: TicketPiece(top: .round(Theme.Radius.card)))

            VStack(alignment: .leading, spacing: Theme.Space.m) {
                HStack {
                    place(String(localized: "HOM"), String(localized: "Home"), .leading)
                    Spacer(minLength: Theme.Space.s)
                    Image(systemName: "airplane").font(look.total).foregroundStyle(look.accent)
                    Spacer(minLength: Theme.Space.s)
                    place(card.code.isEmpty ? "FUN" : card.code, card.title, .trailing)
                }
                HStack(alignment: .top) {
                    fact(String(localized: "Date"), card.date)
                    Spacer()
                    fact(words.shares, "\(card.peopleCount)")
                    Spacer()
                    fact(String(localized: "Class"), String(localized: "Split"))
                }
            }
            .padding(Theme.Space.l)
            .background(look.paper, in: TicketPiece(bottom: .notch(Theme.Size.ticketNotch)))

            VStack(alignment: .leading, spacing: Theme.Space.m) {
                bill
                code.padding(.top, Theme.Space.s)
                Text(words.goodbye).font(look.label).foregroundStyle(look.faint).frame(maxWidth: .infinity)
            }
            .padding(Theme.Space.l)
            .background(look.paper, in: TicketPiece(top: .notch(Theme.Size.ticketNotch), bottom: .round(Theme.Radius.card)))
            .overlay(alignment: .top) { LookRule(look: look).padding(.horizontal, Theme.Space.l) }
        }
    }

    private func place(_ code: String, _ name: String, _ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 0) {
            Text(code).font(look.title).foregroundStyle(look.ink).lineLimit(1).minimumScaleFactor(0.6)
            Text(name).font(look.label).foregroundStyle(look.faint).lineLimit(1)
        }
    }

    // MARK: Arcade

    private var arcade: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            VStack(spacing: Theme.Space.s) {
                HStack(spacing: Theme.Space.s) {
                    ForEach(0..<min(max(card.peopleCount, 1), 8), id: \.self) { _ in PixelHeart(color: look.accent) }
                }
                Text(card.wording?.above ?? String(localized: "Game over")).textCase(.uppercase).font(look.title).foregroundStyle(look.accent)
                Text(card.title).textCase(.uppercase).font(look.strong).foregroundStyle(ReceiptLook.arcadeScore)
                if !card.subtitle.isEmpty { label(card.subtitle) }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            LookRule(look: look)
            bill
            Text("▶ \(words.goodbye)").textCase(.uppercase).font(look.label).foregroundStyle(ReceiptLook.arcadeScore).frame(maxWidth: .infinity)
        }
        .padding(Theme.Space.l)
        .background(look.paper)
        .overlay { Rectangle().strokeBorder(look.ink, lineWidth: Theme.Stroke.heavy) }
        .overlay { Rectangle().strokeBorder(look.accent, lineWidth: Theme.Stroke.heavy).padding(Theme.Stroke.heavy * 2) }
    }

    // MARK: Gazette

    private var gazette: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s + Theme.Space.xs) {
            Text("The Daily Split").font(ReceiptLook.masthead).lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
            VStack(spacing: 3) {
                LookRule(look: look)
                HStack {
                    Text(card.date)
                    Spacer()
                    Text("Price: your share")
                }
                .font(look.label)
                LookRule(look: look)
            }
            Text(headline).font(look.title).fixedSize(horizontal: false, vertical: true)
            Text(story).font(look.body.italic()).foregroundStyle(look.faint)
            LookRule(look: look)
            bill
            LookRule(look: look)
            Text(words.goodbye).font(look.label).foregroundStyle(look.faint).frame(maxWidth: .infinity)
        }
        .foregroundStyle(look.ink)
        .padding(Theme.Space.l)
        .background(look.paper)
    }

    private var headline: String { card.wording?.headline ?? String(localized: "\(card.title) ends with one bill") }
    private var story: String {
        if let deck = card.wording?.deck { return deck }
        return card.isSettled ? String(localized: "\(people), and everyone has paid. Experts are stunned.")
                       : String(localized: "\(people) were there. All of them went home happy.")
    }

    // MARK: Pieces

    /// The items, the total, who pays what and who still owes whom.
    private var bill: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            if !card.items.isEmpty { section(words.items) { rows(card.items) } }
            HStack(alignment: .lastTextBaseline) {
                label(words.total, look.ink)
                Spacer()
                Text(card.total)
                    .font(look.total)
                    .foregroundStyle(design == .arcade ? ReceiptLook.arcadeScore : design == .midnight ? look.accent : look.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, Theme.Space.s)
            .overlay(alignment: .top) { Rectangle().fill(look.ink).frame(height: Theme.Stroke.button) }
            sharesAndDebts
        }
    }

    @ViewBuilder
    private var sharesAndDebts: some View {
        if let problem = card.problem {
            Text(problem).font(look.body).foregroundStyle(look.accent)
        } else if !card.isStory {
            section(words.shares) { rows(card.shares, strong: true) }
            if card.isSettled {
                label(words.settled, look.accent)
            } else {
                section(words.toPay) { rows(card.transfers, strong: true) }
            }
        }
        if let instructions = card.instructions {
            Text(instructions).font(ReceiptLook.small).foregroundStyle(look.faint)
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: design == .diner ? 0 : Theme.Space.s) {
            label(title)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func rows(_ lines: [ShareCard.Line], strong: Bool = false) -> some View {
        ForEach(lines) { line in
            HStack(alignment: .lastTextBaseline, spacing: Theme.Space.s) {
                Text("\(Text(line.label)) \(Text(line.note.map { "(\($0.replacing(" ", with: "\u{00A0}")))" } ?? "").foregroundStyle(look.faint))")
                    .font(strong ? look.strong : look.body)
                    .foregroundStyle(look.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if line.amount.isEmpty {
                    Spacer(minLength: 0)
                } else {
                    LookLeader(look: look)
                    Text(line.amount).font(look.amount).foregroundStyle(look.ink).lineLimit(1).layoutPriority(1)
                }
            }
            // The check is printed with lines to write on.
            .padding(.vertical, design == .diner ? 1 : 0)
            .overlay(alignment: .bottom) {
                if design == .diner { Rectangle().fill(look.faint.opacity(0.4)).frame(height: Theme.Stroke.rule) }
            }
        }
    }

    private func label(_ text: String, _ color: Color? = nil) -> some View {
        Text(text)
            .font(look.label)
            .tracking(Theme.Tracking.label)
            .textCase([.ticket, .pop, .gazette, .cherry].contains(design) ? nil : .uppercase)
            .foregroundStyle(color ?? look.faint)
    }

    private func fact(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            label(title)
            Text(value).font(look.strong).foregroundStyle(look.ink).lineLimit(1)
        }
    }

    private var goodbye: some View { label(words.goodbye).frame(maxWidth: .infinity) }

    private var code: some View {
        VStack(spacing: Theme.Space.xs) {
            Barcode(digits: card.number, color: look.ink).frame(height: Theme.Size.barcode)
            Text(card.number).font(look.label.monospacedDigit()).tracking(Theme.Tracking.maker).foregroundStyle(look.ink).lineLimit(1).minimumScaleFactor(0.5)
        }
    }

    private func mark(_ size: CGFloat, _ color: Color? = nil) -> some View {
        Image("Mark").resizable().scaledToFit().foregroundStyle(color ?? look.ink).frame(width: size, height: size)
    }
}

/// The picture that's sent: the receipt on its background, as tall as it needs or the shape of a story.
struct ReceiptPicture: View {
    let card: ShareCard
    let design: ReceiptDesign
    let format: ReceiptFormat
    /// Your own picture behind it.
    var photo: UIImage?
    /// The receipt already drawn, so a long one can be made to fit.
    let receipt: Image

    var body: some View {
        switch format {
        case .receipt:
            receipt
                .shadow(color: .black.opacity(photo == nil ? 0 : 0.35), radius: Theme.Space.m, y: Theme.Space.s)
                .padding(photo == nil ? Theme.Space.l : Theme.Space.xl)
                .background { backdrop }
                .clipped()
        case .story:
            receipt
                .resizable()
                .scaledToFit()
                .shadow(color: .black.opacity(0.25), radius: Theme.Space.m, y: Theme.Space.s)
                .rotationEffect(.degrees(photo == nil ? -2 : -4))
                .padding(.horizontal, Theme.Space.xl)
                .padding(.vertical, Theme.Size.storyMargin)
                .frame(width: Theme.Size.story.width, height: Theme.Size.story.height)
                .background { backdrop }
                .clipped()
        }
    }

    @ViewBuilder
    private var backdrop: some View {
        if let photo {
            Image(uiImage: photo).resizable().scaledToFill()
        } else if design == .diner {
            Checkers(first: design.look.backdrop[0], second: design.look.backdrop[1])
        } else {
            LinearGradient(colors: design.look.backdrop, startPoint: .top, endPoint: .bottom)
        }
    }

    /// At three pixels to a point: a story is exactly 1080 × 1920.
    @MainActor
    static func render(_ card: ShareCard, design: ReceiptDesign, format: ReceiptFormat, showsAmounts: Bool = true, photo: UIImage? = nil, scale: CGFloat = 3) -> UIImage? {
        let card = format == .story && !card.isStory ? card.story(showsAmounts: showsAmounts) : card
        guard let receipt = image(DesignedReceipt(card: card, design: design), scale) else { return nil }
        return image(ReceiptPicture(card: card, design: design, format: format, photo: photo, receipt: Image(uiImage: receipt)), scale)
    }

    @MainActor
    private static func image(_ view: some View, _ scale: CGFloat) -> UIImage? {
        let renderer = ImageRenderer(content: view.environment(\.colorScheme, .light).dynamicTypeSize(.large))
        renderer.scale = scale
        return renderer.uiImage
    }
}

private struct LookRule: View {
    let look: ReceiptLook

    var body: some View {
        switch look.rule {
        case .dashes: DashedRule(color: look.faint.opacity(0.6))
        case .line: Rectangle().fill(look.ink).frame(height: Theme.Stroke.rule)
        case .none: EmptyView()
        }
    }
}

private struct LookLeader: View {
    let look: ReceiptLook

    var body: some View {
        if look.leader == .none {
            Spacer(minLength: Theme.Space.s)
        } else {
            LeaderLine(color: look.faint.opacity(0.7), dash: look.leader == .dots ? Theme.Stroke.dot : Theme.Stroke.dash)
        }
    }
}

/// Paper that was in a pocket: soft folds, lighter on one side.
private struct Creases: View {
    let paper: Color
    private static let folds: [(x: CGFloat, width: CGFloat)] = [(0.22, 0.16), (0.55, 0.12), (0.86, 0.14)]

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(paper))
            for fold in Self.folds {
                let x = size.width * fold.x, width = size.width * fold.width
                context.fill(Path(CGRect(x: x - width, y: 0, width: width, height: size.height)),
                             with: .linearGradient(Gradient(colors: [.black.opacity(0), .black.opacity(0.14)]), startPoint: CGPoint(x: x - width, y: 0), endPoint: CGPoint(x: x, y: 0)))
                context.fill(Path(CGRect(x: x, y: 0, width: width, height: size.height)),
                             with: .linearGradient(Gradient(colors: [.white.opacity(0.14), .white.opacity(0)]), startPoint: CGPoint(x: x, y: 0), endPoint: CGPoint(x: x + width, y: 0)))
            }
        }
    }
}

/// A happy little receipt. Not a person: it has teeth for a hem.
private struct Slippy: View {
    let paper: Color
    let ink: Color

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            func line(_ points: [CGPoint], _ color: Color, _ width: CGFloat) {
                context.stroke(Path { $0.addLines(points.map { CGPoint(x: $0.x * w, y: $0.y * h) }) }, with: .color(color),
                               style: StrokeStyle(lineWidth: width * w, lineCap: .round, lineJoin: .round))
            }
            func curve(_ from: CGPoint, _ control: CGPoint, _ to: CGPoint, _ color: Color, _ width: CGFloat) {
                context.stroke(Path { path in
                    path.move(to: CGPoint(x: from.x * w, y: from.y * h))
                    path.addQuadCurve(to: CGPoint(x: to.x * w, y: to.y * h), control: CGPoint(x: control.x * w, y: control.y * h))
                }, with: .color(color), style: StrokeStyle(lineWidth: width * w, lineCap: .round))
            }
            // Legs and a wave.
            line([CGPoint(x: 0.40, y: 0.80), CGPoint(x: 0.40, y: 0.96), CGPoint(x: 0.33, y: 0.96)], ink, 0.05)
            line([CGPoint(x: 0.60, y: 0.80), CGPoint(x: 0.60, y: 0.96), CGPoint(x: 0.67, y: 0.96)], ink, 0.05)
            curve(CGPoint(x: 0.76, y: 0.48), CGPoint(x: 0.97, y: 0.46), CGPoint(x: 0.94, y: 0.22), ink, 0.05)
            curve(CGPoint(x: 0.24, y: 0.50), CGPoint(x: 0.04, y: 0.56), CGPoint(x: 0.10, y: 0.70), ink, 0.05)
            // The slip.
            let body = CGRect(x: 0.22 * w, y: 0.06 * h, width: 0.56 * w, height: 0.78 * h)
            context.fill(TicketPiece(top: .round(w * 0.2), bottom: .teeth(h * 0.04)).path(in: body), with: .color(ink))
            for x in [0.41, 0.59] { context.fill(Path(ellipseIn: CGRect(x: x * w - w * 0.025, y: 0.27 * h, width: w * 0.05, height: h * 0.06)), with: .color(paper)) }
            curve(CGPoint(x: 0.42, y: 0.39), CGPoint(x: 0.50, y: 0.48), CGPoint(x: 0.58, y: 0.39), paper, 0.03)
            for (y, end) in [(0.58, 0.68), (0.66, 0.68), (0.74, 0.54)] { line([CGPoint(x: 0.32, y: y), CGPoint(x: end, y: y)], paper.opacity(0.7), 0.02) }
        }
    }
}

/// A life left, in pixels.
private struct PixelHeart: View {
    let color: Color
    private static let rows = ["0110110", "1111111", "1111111", "0111110", "0011100", "0001000"]

    var body: some View {
        Canvas { context, _ in
            for (y, row) in Self.rows.enumerated() {
                for (x, dot) in row.enumerated() where dot == "1" {
                    context.fill(Path(CGRect(x: CGFloat(x) * Theme.Size.pixel, y: CGFloat(y) * Theme.Size.pixel, width: Theme.Size.pixel, height: Theme.Size.pixel)), with: .color(color))
                }
            }
        }
        .frame(width: Theme.Size.pixel * 7, height: Theme.Size.pixel * 6)
    }
}

extension ReceiptDesign {
    var look: ReceiptLook {
        switch self {
        case .classic: .classic
        case .bistro: .bistro
        case .cherry: .cherry
        case .ticket: .ticket
        case .pop: .pop
        case .diner: .diner
        case .boarding: .boarding
        case .arcade: .arcade
        case .gazette: .gazette
        case .midnight: .midnight
        }
    }
}
