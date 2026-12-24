import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO
import Vision

/// Finds the text in a photo of a receipt. All on this device: the photo goes nowhere and isn't kept.
enum ReceiptReader {
    struct Piece {
        var text: String
        /// Corners, 0...1 from the bottom left.
        var topLeft: CGPoint, topRight: CGPoint, bottomLeft: CGPoint, bottomRight: CGPoint
        var confidence = 1.0

        var corners: [CGPoint] { [topLeft, topRight, bottomLeft, bottomRight] }
    }

    struct Page {
        var lines: [TextLine]
        /// The picture they were found on: the photo, or just its paper when that read better.
        var picture: CGImage
    }

    static func lines(in image: CGImage, exponent: Int) async throws -> [TextLine] {
        try await page(in: image, exponent: exponent).lines
    }

    /// Every way of reading a photo misses different lines, but a receipt says what its items add up to. So this
    /// tries several, from quick to thorough, stops when the items match what's printed, and otherwise returns
    /// the closest.
    /// - Parameter exponent: decimal digits of the currency, for `ReceiptParser`.
    static func page(in image: CGImage, exponent: Int) async throws -> Page {
        try await Task.detached(priority: .userInitiated) {
            let parser = ReceiptParser(exponent: exponent)
            var best: (page: Page, receipt: ScannedReceipt)?
            var problem: Error?
            /// True when there's no need to look further.
            func consider(_ pieces: [Piece], _ picture: CGImage) -> Bool {
                let lines = straightened(pieces, size: CGSize(width: picture.width, height: picture.height))
                let receipt = parser.parse(lines)
                if best.map({ receipt.isBetterRead(than: $0.receipt) }) ?? true { best = (Page(lines: lines, picture: picture), receipt) }
                return receipt.addsUp
            }
            // The photo itself; then only the paper, flattened and with shadows evened out.
            for prepare in [{ $0 }, clean] as [(CGImage) -> CGImage?] {
                guard let picture = prepare(image) else { continue }
                // One way failing, such as when memory is short, shouldn't lose what the others find.
                var whole: [Piece] = [], close: [Piece] = []
                do { whole = try recognise(picture) } catch { problem = error }
                if !whole.isEmpty, consider(whole, picture) { break }
                do { close = try inStrips(picture) } catch { problem = error }
                if !close.isEmpty, consider(close, picture) || consider(filled(close, from: whole), picture)
                    || consider(filled(whole, from: close), picture) { break }
            }
            if best == nil, let problem { throw problem }
            return best?.page ?? Page(lines: [], picture: image)
        }.value
    }

    /// The right way up, and big enough to read. Nil when the data isn't a picture.
    static func image(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            // A long receipt is tall and narrow: with less than this its text gets too small.
            kCGImageSourceThumbnailMaxPixelSize: 6000,
        ] as CFDictionary)
    }

    // MARK: Ways of reading

    /// Points are 0...1 from the bottom left.
    private static func recognise(_ image: CGImage) throws -> [Piece] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        // Correcting words also "corrects" prices and dish names.
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { result in
            result.topCandidates(1).first.map {
                Piece(text: $0.string, topLeft: result.topLeft, topRight: result.topRight, bottomLeft: result.bottomLeft,
                      bottomRight: result.bottomRight, confidence: Double($0.confidence))
            }
        }
    }

    /// Vision looks at a small copy of the picture, so on a long receipt it skips most lines: 6 of 35 items were
    /// read in one test. Strips keep the text big.
    private static func inStrips(_ image: CGImage) throws -> [Piece] {
        let size = CGSize(width: image.width, height: image.height)
        var found: [Piece] = []
        for strip in strips(of: size) {
            guard let part = image.cropping(to: strip.area) else { continue }
            let bottom = (size.height - strip.area.maxY) / size.height, share = strip.area.height / size.height
            func onPage(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x, y: bottom + point.y * share) }
            for piece in try recognise(part) {
                let moved = Piece(text: piece.text, topLeft: onPage(piece.topLeft), topRight: onPage(piece.topRight),
                                  bottomLeft: onPage(piece.bottomLeft), bottomRight: onPage(piece.bottomRight), confidence: piece.confidence)
                // Where strips overlap, each piece of text belongs to the one it's further inside.
                if strip.owns.contains((1 - box(moved).midY) * size.height) { found.append(moved) }
            }
        }
        return found
    }

    /// Strips a little taller than they step, so no line is only ever cut in half. Measured from the top;
    /// `owns` has no gaps or overlaps.
    static func strips(of size: CGSize) -> [(area: CGRect, owns: Range<CGFloat>)] {
        let count = max(2, Int((size.height / max(size.width, 1)).rounded(.up)))
        let step = size.height / CGFloat(count), overlap = step * 0.15
        return (0..<count).map { index in
            let top = CGFloat(index) * step, bottom = top + step
            let area = CGRect(x: 0, y: top - overlap, width: size.width, height: step + overlap * 2)
            return (area.integral.intersection(CGRect(origin: .zero, size: size)),
                    (index == 0 ? -.infinity : top)..<(index == count - 1 ? .infinity : bottom))
        }
    }

    /// One reading, with what only the other one found put in its gaps.
    static func filled(_ pieces: [Piece], from other: [Piece]) -> [Piece] {
        let taken = pieces.map(box)
        return pieces + other.filter { piece in
            let mine = box(piece)
            return !taken.contains { box in
                let shared = box.intersection(mine)
                return !shared.isNull && shared.width * shared.height > 0.2 * min(box.width * box.height, mine.width * mine.height)
            }
        }
    }

    private static func box(_ piece: Piece) -> CGRect {
        let xs = [piece.topLeft.x, piece.topRight.x, piece.bottomLeft.x, piece.bottomRight.x]
        let ys = [piece.topLeft.y, piece.topRight.y, piece.bottomLeft.y, piece.bottomRight.y]
        return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }

    /// Just the paper, seen from straight above, with shadows and grey print evened out. When no paper is
    /// found, the whole picture is evened out.
    private static func clean(_ image: CGImage) -> CGImage? {
        var picture = CIImage(cgImage: image)
        let request = VNDetectDocumentSegmentationRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        if let paper = request.results?.first, paper.confidence > 0.7 {
            let extent = picture.extent
            func corner(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x * extent.width, y: point.y * extent.height) }
            let flatten = CIFilter.perspectiveCorrection()
            flatten.inputImage = picture
            flatten.topLeft = corner(paper.topLeft)
            flatten.topRight = corner(paper.topRight)
            flatten.bottomLeft = corner(paper.bottomLeft)
            flatten.bottomRight = corner(paper.bottomRight)
            if let flat = flatten.outputImage, min(flat.extent.width, flat.extent.height) > 200 { picture = flat }
        }
        // Small print reads better a bit larger.
        let scale = min(3, max(1, 1600 / picture.extent.width))
        if scale > 1 { picture = picture.applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: scale]) }
        let enhance = CIFilter.documentEnhancer()
        enhance.inputImage = picture
        enhance.amount = 1
        let result = enhance.outputImage ?? picture
        return CIContext().createCGImage(result, from: picture.extent.integral)
    }

    // MARK: Pictures of lines

    /// A small picture of one line, with a little room around it.
    static func strip(of picture: CGImage, at spot: CGRect) -> Data? {
        let size = CGSize(width: picture.width, height: picture.height)
        let place = CGRect(x: spot.minX * size.width, y: spot.minY * size.height, width: spot.width * size.width, height: spot.height * size.height)
        guard place.width > 8, place.height > 4 else { return nil }
        let room = place.insetBy(dx: -place.height, dy: -place.height * 0.45).intersection(CGRect(origin: .zero, size: size)).integral
        return picture.cropping(to: room).flatMap { PhotoData.shrunk($0, to: 900) }
    }

    // MARK: Straightening

    /// Turns the text level when the photo was taken at an angle, so a name and its price end up side by side.
    /// Vision's points are 0...1 from the bottom left.
    static func straightened(_ found: [Piece], size: CGSize) -> [TextLine] {
        let angle = slant(of: found.map { piece in
            piece.corners.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
        })
        let turn = CGAffineTransform(rotationAngle: -angle)
        let turned = found.map { piece in
            (piece, piece.corners.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height).applying(turn) })
        }
        let points = turned.flatMap(\.1)
        guard let minX = points.map(\.x).min(), let maxX = points.map(\.x).max(),
              let minY = points.map(\.y).min(), let maxY = points.map(\.y).max(), maxX > minX, maxY > minY else { return [] }
        return turned.map { piece, corners in
            let xs = corners.map(\.x), ys = corners.map(\.y), place = box(piece)
            return TextLine(text: piece.text, box: CGRect(
                x: (xs.min()! - minX) / (maxX - minX), y: (maxY - ys.max()!) / (maxY - minY),
                width: (xs.max()! - xs.min()!) / (maxX - minX), height: (ys.max()! - ys.min()!) / (maxY - minY)),
                spot: CGRect(x: place.minX, y: 1 - place.maxY, width: place.width, height: place.height), confidence: piece.confidence)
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
