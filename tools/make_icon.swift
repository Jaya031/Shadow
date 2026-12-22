// Draws the app icon. Run: swift tools/make_icon.swift Shadow/Assets.xcassets/AppIcon.appiconset/icon.png
import AppKit
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let c = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func col(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: cs, components: [r, g, b, a])! }
c.drawLinearGradient(CGGradient(colorsSpace: cs, colors: [col(0.08, 0.42, 0.5), col(0.07, 0.09, 0.24)] as CFArray, locations: [0, 1])!,
                     start: CGPoint(x: 0, y: 1024), end: CGPoint(x: 1024, y: 0), options: [])
// A voice wave, and its fainter echo behind it: the learner who follows.
let h: [CGFloat] = [170, 330, 540, 380, 620, 300, 180]
for (dx, dy, a) in [(CGFloat(54), CGFloat(-54), CGFloat(0.28)), (0, 0, 1)] {
    c.setFillColor(col(1, 1, 1, a))
    for (i, v) in h.enumerated() {
        let r = CGRect(x: 160 + CGFloat(i) * 96 + dx, y: 540 - v / 2 + dy, width: 54, height: v)
        c.addPath(CGPath(roundedRect: r, cornerWidth: 27, cornerHeight: 27, transform: nil)); c.fillPath()
    }
}
try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
