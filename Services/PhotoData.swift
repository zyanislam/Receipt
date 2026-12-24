import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Turns any picture into a small square JPEG for a profile circle. Drawing it afresh leaves out the
/// original's hidden details, such as where it was taken.
enum PhotoData {
    static let side = 400

    /// Nil when the data isn't a picture.
    static func profile(from data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int,
              min(width, height) > 0 else { return nil }
        // Big enough that the short side still fills the square, but never the full-size original.
        let longest = min(max(width, height), side * max(width, height) / min(width, height) + 1, side * 10)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, // the right way up
            kCGImageSourceThumbnailMaxPixelSize: longest,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        context.interpolationQuality = .high
        let scale = CGFloat(side) / CGFloat(min(image.width, image.height))
        let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
        context.draw(image, in: CGRect(x: (CGFloat(side) - size.width) / 2, y: (CGFloat(side) - size.height) / 2,
                                       width: size.width, height: size.height))
        return context.makeImage().flatMap { jpeg($0, quality: 0.8) }
    }

    /// A receipt small enough to keep hundreds of, and still readable.
    static func receipt(from image: CGImage) -> Data? { shrunk(image, to: 1600) }

    /// A JPEG whose longest side is at most this.
    static func shrunk(_ image: CGImage, to longest: CGFloat) -> Data? {
        let scale = min(1, longest / CGFloat(max(image.width, image.height)))
        let width = max(1, Int(CGFloat(image.width) * scale)), height = max(1, Int(CGFloat(image.height) * scale))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage().flatMap { jpeg($0, quality: 0.6) }
    }

    /// Pages of a long receipt as one picture, top to bottom.
    static func stacked(_ pages: [Data]) -> Data? {
        guard pages.count > 1 else { return pages.first }
        let images = pages.compactMap(ReceiptReader.image)
        guard let width = images.map(\.width).max() else { return nil }
        let heights = images.map { $0.height * width / $0.width }
        guard let context = CGContext(data: nil, width: width, height: heights.reduce(0, +), bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        var top = heights.reduce(0, +)
        for (image, height) in zip(images, heights) {
            top -= height
            context.draw(image, in: CGRect(x: 0, y: top, width: width, height: height))
        }
        return context.makeImage().flatMap { jpeg($0, quality: 0.6) }
    }

    private static func jpeg(_ image: CGImage, quality: Double) -> Data? {
        let result = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(result, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? result as Data : nil
    }
}
