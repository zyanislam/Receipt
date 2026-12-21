// Draws Receipt's mark into the asset catalog and the README: the app icons (light, dark, tinted),
// the launch-screen mark, the vector template used in the navigation bar, and docs/images/logo-*.svg.
//
// Usage, from the repo root (compiling first; interpreted it is slow):
//   swiftc -O scripts/render-mark.swift -o /tmp/render-mark && /tmp/render-mark
// The output is deterministic, so re-running without changes leaves git clean.
//
// The mark is "The exception": an asterisk like the ones printed on receipts, six even arms for a
// group of friends, with one pulled away for the friend who pays differently.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Six arms, 60° apart: angle (degrees, y up), and where each starts and ends from the hub.
let arms: [(angle: Double, start: Double, end: Double)] = (0..<6).map { index in
    let angle = 30 + Double(index) * 60
    return index == 0 ? (angle, 22, 48) : (angle, 0, 40)
}
let strokeWidth = 14.5

func corners(_ arm: (angle: Double, start: Double, end: Double)) -> [(Double, Double)] {
    let a = arm.angle * .pi / 180
    let ux = cos(a), uy = sin(a), px = -uy, py = ux, h = strokeWidth / 2
    let s = arm.start, e = arm.end
    return [(s * ux + h * px, s * uy + h * py), (e * ux + h * px, e * uy + h * py),
            (e * ux - h * px, e * uy - h * py), (s * ux - h * px, s * uy - h * py)]
}

let allCorners = arms.flatMap(corners)
let minX = allCorners.map(\.0).min()!, maxX = allCorners.map(\.0).max()!
let minY = allCorners.map(\.1).min()!, maxY = allCorners.map(\.1).max()!
let markW = maxX - minX, markH = maxY - minY

// MARK: Rendering

struct RGB { var r: Double, g: Double, b: Double }
func rgb(_ hex: UInt32) -> RGB {
    RGB(r: Double((hex >> 16) & 0xFF) / 255, g: Double((hex >> 8) & 0xFF) / 255, b: Double(hex & 0xFF) / 255)
}

/// Coverage of the mark (0...1) on a size×size canvas, the mark's bounding box `fraction` of the canvas.
func coverage(size: Int, fraction: Double) -> [Double] {
    let scale = fraction * Double(size) / max(markW, markH)
    let ox = Double(size) / 2 - (minX + markW / 2) * scale
    let oy = Double(size) / 2 - (minY + markH / 2) * scale
    var gray = [UInt8](repeating: 0, count: size * size)
    let ctx = CGContext(data: &gray, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size,
                        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
    ctx.setShouldAntialias(true)
    ctx.setFillColor(gray: 1, alpha: 1)
    for arm in arms {
        let c = corners(arm).map { CGPoint(x: ox + $0.0 * scale, y: oy + $0.1 * scale) }
        ctx.addLines(between: c)
        ctx.closePath()
        ctx.fillPath()
    }
    // Bitmap memory is top row first, which is what the PNG writer wants.
    return gray.map { Double($0) / 255 }
}

func writePNG(_ path: String, size: Int, coverage cov: [Double], ink: RGB, paper: RGB?) {
    var px = [UInt8](repeating: 0, count: size * size * 4)
    for i in 0..<(size * size) {
        let a = cov[i]
        if let paper {
            px[i * 4] = UInt8((paper.r + (ink.r - paper.r) * a) * 255 + 0.5)
            px[i * 4 + 1] = UInt8((paper.g + (ink.g - paper.g) * a) * 255 + 0.5)
            px[i * 4 + 2] = UInt8((paper.b + (ink.b - paper.b) * a) * 255 + 0.5)
            px[i * 4 + 3] = 255
        } else { // premultiplied
            px[i * 4] = UInt8(ink.r * a * 255 + 0.5)
            px[i * 4 + 1] = UInt8(ink.g * a * 255 + 0.5)
            px[i * 4 + 2] = UInt8(ink.b * a * 255 + 0.5)
            px[i * 4 + 3] = UInt8(a * 255 + 0.5)
        }
    }
    let info = paper == nil ? CGImageAlphaInfo.premultipliedLast.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue
    let ctx = CGContext(data: &px, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)!
    let image = ctx.makeImage()!
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
    print("wrote", path)
}

func writeSVG(_ path: String, fill: String = "#000000") {
    let pad = 1.0
    var d = ""
    for arm in arms {
        let c = corners(arm).map { ($0.0 - minX + pad, maxY - $0.1 + pad) } // flip y for SVG
        d += "M\(c.map { String(format: "%.2f %.2f", $0.0, $0.1) }.joined(separator: " L"))Z"
    }
    let svg = """
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 \(String(format: "%.2f", markW + 2 * pad)) \(String(format: "%.2f", markH + 2 * pad))">
    <path fill="\(fill)" fill-rule="nonzero" d="\(d)"/>
    </svg>

    """
    try! svg.write(toFile: path, atomically: true, encoding: .utf8)
    print("wrote", path)
}

let catalog = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources/Assets.xcassets"
guard FileManager.default.fileExists(atPath: "\(catalog)/AppIcon.appiconset") else {
    print("No asset catalog at \(catalog). Run from the repo root or pass its path.")
    exit(1)
}
let icons = "\(catalog)/AppIcon.appiconset"
let launch = "\(catalog)/LaunchMark.imageset"
let paper = rgb(0xFFFFFF), inkLight = rgb(0x161615), inkDark = rgb(0xF2F2F0)

// App icon: light on paper, dark and tinted on transparent.
let icon = coverage(size: 1024, fraction: 0.70)
writePNG("\(icons)/AppIcon.png", size: 1024, coverage: icon, ink: inkLight, paper: paper)
writePNG("\(icons)/AppIcon-Dark.png", size: 1024, coverage: icon, ink: inkDark, paper: nil)
writePNG("\(icons)/AppIcon-Tinted.png", size: 1024, coverage: icon, ink: rgb(0xFFFFFF), paper: nil)

// Launch mark, 120 pt square, light and dark ink.
for (scale, suffix) in [(2, "@2x"), (3, "@3x")] {
    let size = 120 * scale
    let cov = coverage(size: size, fraction: 0.92)
    writePNG("\(launch)/LaunchMark\(suffix).png", size: size, coverage: cov, ink: rgb(0x111111), paper: nil)
    writePNG("\(launch)/LaunchMark-Dark\(suffix).png", size: size, coverage: cov, ink: rgb(0xF2F2F2), paper: nil)
}

// Vector template for the navigation bar.
writeSVG("\(catalog)/Mark.imageset/Mark.svg")

// The README's logo, for light and dark pages.
if CommandLine.arguments.count == 1 {
    writeSVG("docs/images/logo-light.svg", fill: "#111111")
    writeSVG("docs/images/logo-dark.svg", fill: "#F2F2F2")
}
