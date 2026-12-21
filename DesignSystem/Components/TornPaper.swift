import SwiftUI

/// A strip of receipt paper with torn, zig-zag top and bottom edges.
struct TornPaper: Shape {
    var tooth: CGFloat = Theme.Size.tornEdge

    func path(in rect: CGRect) -> Path {
        let count = max(1, Int((rect.width / (tooth * 2)).rounded()))
        let step = rect.width / CGFloat(count)
        return Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY + tooth))
            for index in 0..<count {
                let x = rect.minX + CGFloat(index) * step
                path.addLine(to: CGPoint(x: x + step / 2, y: rect.minY))
                path.addLine(to: CGPoint(x: x + step, y: rect.minY + tooth))
            }
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - tooth))
            for index in 0..<count {
                let x = rect.maxX - CGFloat(index) * step
                path.addLine(to: CGPoint(x: x - step / 2, y: rect.maxY))
                path.addLine(to: CGPoint(x: x - step, y: rect.maxY - tooth))
            }
            path.closeSubpath()
        }
    }
}
