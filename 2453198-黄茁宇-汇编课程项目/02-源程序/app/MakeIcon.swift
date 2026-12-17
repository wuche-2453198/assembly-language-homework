// Render the scanner glyph at each native icon size, without external assets.
import Foundation
import CoreGraphics
import ImageIO

let directory = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
let rgb = CGColorSpaceCreateDeviceRGB()
let jade = CGColor(red: 0.01, green: 0.44, blue: 0.39, alpha: 1)
let mint = CGColor(red: 0.15, green: 0.80, blue: 0.63, alpha: 1)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                            bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: CGFloat(pixels) / 100, y: CGFloat(pixels) / 100)
        func rect(_ frame: CGRect, _ r: CGFloat) -> CGPath {
            CGPath(roundedRect: frame, cornerWidth: r, cornerHeight: r, transform: nil)
        }
        ctx.addPath(rect(CGRect(x: 9, y: 9, width: 82, height: 82), 18))
        ctx.clip()
        let gradient = CGGradient(colorsSpace: rgb, colors: [mint, jade] as CFArray, locations: nil)!
        ctx.drawLinearGradient(gradient, start: CGPoint(x: 20, y: 91), end: CGPoint(x: 65, y: 9), options: [])
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.addPath(rect(CGRect(x: 30, y: 23, width: 40, height: 54), 5))
        ctx.fillPath()
        ctx.setFillColor(jade)
        for (i, length) in [14, 26, 22].enumerated() {
            ctx.addPath(rect(CGRect(x: 37, y: 64 - 8 * i, width: length, height: 3), 1.5))
            ctx.fillPath()
        }
        ctx.setFillColor(CGColor(red: 0.05, green: 0.29, blue: 0.28, alpha: 1))
        ctx.addPath(rect(CGRect(x: 20, y: 37, width: 60, height: 4), 2))
        ctx.fillPath()
        let suffix = scale == 2 ? "@2x" : ""
        let url = directory.appendingPathComponent("icon_\(size)x\(size)\(suffix).png")
        let target = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(target, ctx.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(target))
    }
}
