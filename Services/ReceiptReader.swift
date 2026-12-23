import CoreGraphics
import Foundation
import ImageIO
import Vision

/// Finds the text in photos of a receipt. All on this device: the photo goes nowhere and isn't kept.
enum ReceiptReader {
    /// Pages are read in order, one under the other.
    static func lines(in pages: [CGImage]) async throws -> [TextLine] {
        var all: [TextLine] = []
        for (index, page) in pages.enumerated() {
            let found = try await lines(in: page)
            all += found.map { line in
                TextLine(text: line.text, box: line.box.offsetBy(dx: 0, dy: CGFloat(index)))
            }
        }
        return all
    }

    /// The right way up, and big enough to read. Nil when the data isn't a picture.
    static func image(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 4000,
        ] as CFDictionary)
    }

    private static func lines(in image: CGImage) async throws -> [TextLine] {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            // Correcting words also "corrects" prices and dish names.
            request.usesLanguageCorrection = false
            try VNImageRequestHandler(cgImage: image).perform([request])
            let found = (request.results ?? []).compactMap { result -> (String, VNRecognizedTextObservation)? in
                result.topCandidates(1).first.map { ($0.string, result) }
            }
            let size = CGSize(width: image.width, height: image.height)
            return straightened(found.map { ($0.0, $0.1.topLeft, $0.1.topRight, $0.1.bottomLeft, $0.1.bottomRight) }, size: size)
        }.value
    }

    /// Turns the text level when the photo was taken at an angle, so a name and its price end up side by side.
    /// Vision's points are 0...1 from the bottom left.
    static func straightened(_ found: [(String, CGPoint, CGPoint, CGPoint, CGPoint)], size: CGSize) -> [TextLine] {
        let angle = slant(of: found.map { _, a, b, c, d in
            [a, b, c, d].map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
        })
        let turn = CGAffineTransform(rotationAngle: -angle)
        let turned = found.map { text, a, b, c, d in
            (text, [a, b, c, d].map { CGPoint(x: $0.x * size.width, y: $0.y * size.height).applying(turn) })
        }
        let points = turned.flatMap(\.1)
        guard let minX = points.map(\.x).min(), let maxX = points.map(\.x).max(),
              let minY = points.map(\.y).min(), let maxY = points.map(\.y).max(), maxX > minX, maxY > minY else { return [] }
        return turned.map { text, corners in
            let xs = corners.map(\.x), ys = corners.map(\.y)
            return TextLine(text: text, box: CGRect(
                x: (xs.min()! - minX) / (maxX - minX), y: (maxY - ys.max()!) / (maxY - minY),
                width: (xs.max()! - xs.min()!) / (maxX - minX), height: (ys.max()! - ys.min()!) / (maxY - minY)))
        }
    }

    /// How far the page is turned, in radians. Three clues, of which the middle one wins, since any one can be
    /// wrong: how the text itself leans (iOS 18 often calls slanted text level), and how the left edges of the
    /// names and the right edges of the prices drift down the page. Getting this wrong is worse than it sounds:
    /// at about 4° every name lines up with the next row's price.
    /// - Parameter pieces: corners in points, y up: top left, top right, bottom left, bottom right.
    static func slant(of pieces: [[CGPoint]]) -> CGFloat {
        let leans = pieces
            .map { (dx: $0[1].x - $0[0].x, dy: $0[1].y - $0[0].y) }
            .sorted { hypot($0.dx, $0.dy) > hypot($1.dx, $1.dy) } // the longest show it best
            .prefix(12).map { atan2($0.dy, $0.dx) }.sorted()
        guard !leans.isEmpty else { return 0 }
        let lean = leans[leans.count / 2]

        let boxes = pieces.map { corners -> CGRect in
            let xs = corners.map(\.x), ys = corners.map(\.y)
            return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
        }
        let page = boxes.dropFirst().reduce(boxes[0]) { $0.union($1) }
        let left = drift(boxes.filter { $0.minX < page.minX + page.width * 0.3 }.map { CGPoint(x: $0.minX, y: $0.midY) })
        let right = drift(boxes.filter { $0.minX > page.midX && $0.maxX > page.maxX - page.width * 0.3 }.map { CGPoint(x: $0.maxX, y: $0.midY) })
        guard let left, let right else { return lean }
        return [lean, left, right].sorted()[1]
    }

    /// The angle of an edge that should be upright: the median over every pair of points, so indents and
    /// centred headings don't pull it. Nil with too few points to tell.
    private static func drift(_ points: [CGPoint]) -> CGFloat? {
        guard points.count >= 4 else { return nil }
        let height = points.map(\.y).max()! - points.map(\.y).min()!
        var angles: [CGFloat] = []
        for (index, a) in points.enumerated() {
            for b in points[(index + 1)...] where abs(a.y - b.y) > height * 0.2 {
                angles.append(atan(-(a.x - b.x) / (a.y - b.y)))
            }
        }
        return angles.isEmpty ? nil : angles.sorted()[angles.count / 2]
    }
}
