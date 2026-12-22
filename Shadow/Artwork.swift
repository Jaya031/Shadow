import SwiftUI

/// Colours for a clip: from its picture if it has one, otherwise from its ID (always the same for one clip).
enum Palette {
    static func colours(for clip: Clip, image: UIImage?) -> [Color] {
        if let image, let sampled = sample(image) { return sampled }
        let seed = clip.id.utf8.reduce(UInt64(5381)) { ($0 &* 33) ^ UInt64($1) }
        let hue = Double(seed % 360) / 360
        return [0, 0.09, 0.17, 0.92].enumerated().map { i, shift in
            Color(hue: (hue + shift).truncatingRemainder(dividingBy: 1), saturation: 0.72, brightness: [0.62, 0.42, 0.55, 0.3][i])
        }
    }

    /// Shrinks the picture to 2 x 2 pixels and reads the four colours. Bright colours are darkened so white text stays readable.
    private static func sample(_ image: UIImage) -> [Color]? {
        guard let cg = image.cgImage else { return nil }
        var px = [UInt8](repeating: 0, count: 16)
        guard let ctx = CGContext(data: &px, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 8,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 2, height: 2))
        return (0..<4).map { i in
            let c = UIColor(red: CGFloat(px[i * 4]) / 255, green: CGFloat(px[i * 4 + 1]) / 255, blue: CGFloat(px[i * 4 + 2]) / 255, alpha: 1)
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            c.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
            return Color(hue: h, saturation: min(1, s * 1.2), brightness: min(0.6, max(0.2, b)))
        }
    }
}

struct ArtworkTile: View {
    let clip: Clip
    let image: UIImage?
    var size: CGFloat = 56
    var rounded = true

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                LinearGradient(colors: Array(Palette.colours(for: clip, image: nil).prefix(2)), startPoint: .topLeading, endPoint: .bottomTrailing)
                    .overlay {
                        Text(clip.title.prefix(1).uppercased()).font(.system(size: size * 0.44, weight: .bold)).foregroundStyle(.white.opacity(0.9))
                    }
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: rounded ? size * 0.16 : 0, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Slow-moving colour field behind the lyrics.
struct MovingBackground: View {
    let colours: [Color]
    let moving: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: !moving || reduceMotion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let x = Float(0.5 + 0.28 * sin(t * 0.31)), y = Float(0.5 + 0.24 * cos(t * 0.23))
            let c = colours
            MeshGradient(width: 3, height: 3, points: [
                [0, 0], [0.5, 0], [1, 0],
                [0, Float(0.5 + 0.2 * sin(t * 0.19))], [x, y], [1, Float(0.5 + 0.2 * cos(t * 0.27))],
                [0, 1], [0.5, 1], [1, 1],
            ], colors: [c[0], c[1], c[2], c[3], c[0], c[1], c[2], c[3], c[3]])
        }
        .overlay(.black.opacity(0.28))
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
