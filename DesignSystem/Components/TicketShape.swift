import SwiftUI

/// A piece of a ticket. Stacked, pieces make one with notches where it tears.
struct TicketPiece: Shape {
    enum Edge: Equatable {
        case flat
        case round(CGFloat)
        /// A quarter bite out of both corners. Two pieces that meet make a half circle.
        case notch(CGFloat)
        /// Punched all along, like a stamp.
        case punched(CGFloat)
        /// Torn off on a blade.
        case teeth(CGFloat)
    }

    var top = Edge.flat
    var bottom = Edge.flat

    func path(in rect: CGRect) -> Path {
        func radius(_ edge: Edge) -> CGFloat { if case .round(let radius) = edge { radius } else { 0 } }
        let sheet = UnevenRoundedRectangle(topLeadingRadius: radius(top), bottomLeadingRadius: radius(bottom),
                                           bottomTrailingRadius: radius(bottom), topTrailingRadius: radius(top)).path(in: rect)
        var bites = Path()
        for (edge, y) in [(top, rect.minY), (bottom, rect.maxY)] {
            switch edge {
            case .flat, .round: break
            case .notch(let radius):
                for x in [rect.minX, rect.maxX] { bites.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)) }
            case .punched(let radius):
                let count = max(1, Int((rect.width / (radius * 3.4)).rounded()))
                let step = rect.width / CGFloat(count)
                for index in 0..<count {
                    bites.addEllipse(in: CGRect(x: rect.minX + (CGFloat(index) + 0.5) * step - radius, y: y - radius, width: radius * 2, height: radius * 2))
                }
            case .teeth(let depth):
                let count = max(1, Int((rect.width / (depth * 2)).rounded()))
                let step = rect.width / CGFloat(count), inward = y == rect.minY ? depth : -depth
                for index in 0...count {
                    let x = rect.minX + CGFloat(index) * step
                    bites.move(to: CGPoint(x: x - step / 2, y: y))
                    bites.addLines([CGPoint(x: x - step / 2, y: y - inward), CGPoint(x: x + step / 2, y: y - inward), CGPoint(x: x + step / 2, y: y), CGPoint(x: x, y: y + inward), CGPoint(x: x - step / 2, y: y)])
                    bites.closeSubpath()
                }
            }
        }
        return bites.isEmpty ? sheet : sheet.subtracting(bites)
    }
}

/// Bars made from digits, so the same receipt always gets the same ones. For looks: no scanner reads it.
struct Barcode: View {
    let digits: String
    let color: Color

    var body: some View {
        Canvas { context, size in
            let widths = digits.unicodeScalars.flatMap { digit -> [CGFloat] in
                let value = Int(digit.value) % 10
                return [CGFloat(1 + value % 3), CGFloat(1 + (value / 3) % 2), CGFloat(1 + (value * 7) % 4), CGFloat(1 + (value + 1) % 3)]
            }
            let unit = size.width / max(1, widths.reduce(0, +))
            var x: CGFloat = 0
            for (index, width) in widths.enumerated() {
                if index.isMultiple(of: 2) { context.fill(Path(CGRect(x: x, y: 0, width: width * unit, height: size.height)), with: .color(color)) }
                x += width * unit
            }
        }
        .accessibilityHidden(true)
    }
}

/// Squares in two colours, like a diner's tablecloth.
struct Checkers: View {
    let first: Color
    let second: Color
    var side: CGFloat = Theme.Size.checker

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(first))
            for row in 0...Int(size.height / side) {
                for column in 0...Int(size.width / side) where (row + column).isMultiple(of: 2) {
                    context.fill(Path(CGRect(x: CGFloat(column) * side, y: CGFloat(row) * side, width: side, height: side)), with: .color(second))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
