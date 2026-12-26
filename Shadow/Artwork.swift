import SwiftUI
import Vision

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
                FocusedImage(image: image, focus: clip.focusPoint)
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

/// Fills any shape with a picture and keeps its subject as near to the centre as the edges allow.
struct FocusedImage: View {
    let image: UIImage
    let focus: CGPoint

    var body: some View {
        GeometryReader { geo in
            let r = Picture.placement(of: image.size, in: geo.size, focus: focus)
            Image(uiImage: image).resizable().frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
        }
        .clipped()
        .allowsHitTesting(false)   // the parts outside the cut are invisible, but they would still take taps
    }
}

/// A wide picture. 16:9 is the shape of the source, so nothing is lost there.
struct Banner: View {
    let clip: Clip
    let image: UIImage?
    var ratio: CGFloat = 16 / 9
    var radius: CGFloat = 20

    var body: some View {
        Group {
            if let image { FocusedImage(image: image, focus: clip.focusPoint) }
            else { LinearGradient(colors: Array(Palette.colours(for: clip, image: nil).prefix(2)), startPoint: .topLeading, endPoint: .bottomTrailing) }
        }
        .aspectRatio(ratio, contentMode: .fit)
        .clipShape(.rect(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// The pictures of a scene, with a swipe between them.
struct PictureStrip: View {
    let clip: Clip
    let images: [UIImage]
    @State private var shown: Int? = 0

    var body: some View {
        if !images.isEmpty {
            VStack(spacing: 10) {
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(images.indices, id: \.self) { i in
                            Banner(clip: i == 0 ? clip : clip.withoutFocus, image: images[i]).containerRelativeFrame(.horizontal).id(i)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned(limitBehavior: .always)).scrollPosition(id: $shown).scrollIndicators(.hidden)
                .clipShape(.rect(cornerRadius: 20, style: .continuous))
                if images.count > 1 {
                    HStack(spacing: 7) {
                        ForEach(images.indices, id: \.self) { i in
                            Circle().fill(.white.opacity(i == (shown ?? 0) ? 0.95 : 0.3)).frame(width: 7, height: 7)
                        }
                    }
                    .animation(.snappy, value: shown)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Pictures of the scene").accessibilityValue("\((shown ?? 0) + 1) of \(images.count)")
            .accessibilityAdjustableAction { direction in
                withAnimation { shown = min(images.count - 1, max(0, (shown ?? 0) + (direction == .increment ? 1 : -1))) }
            }
        }
    }
}

enum Picture {
    /// Where a picture goes, so that it fills the box and the focus point is as central as possible.
    static func placement(of size: CGSize, in box: CGSize, focus: CGPoint) -> CGRect {
        guard size.width > 0, size.height > 0 else { return CGRect(origin: .zero, size: box) }
        let scale = max(box.width / size.width, box.height / size.height)
        let w = size.width * scale, h = size.height * scale
        return CGRect(x: min(0, max(box.width - w, box.width / 2 - focus.x * w)), y: min(0, max(box.height - h, box.height / 2 - focus.y * h)), width: w, height: h)
    }

    /// Makes a photo small enough to store, turned the right way up.
    static func prepared(_ data: Data, longest: CGFloat = 1600) -> UIImage? {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = min(1, longest / max(image.size.width * image.scale, image.size.height * image.scale)) * image.scale
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    }

    /// The centre of the faces, or of the part that people look at first. Nothing leaves the iPhone.
    static func focus(in image: UIImage) async -> [Double]? {
        guard let cg = image.cgImage else { return nil }
        return await Task.detached {
            let faces = VNDetectFaceRectanglesRequest(), look = VNGenerateAttentionBasedSaliencyImageRequest()
            let handler = VNImageRequestHandler(cgImage: cg)
            try? handler.perform([faces])
            var boxes = (faces.results ?? []).map(\.boundingBox)
            if boxes.isEmpty {
                try? handler.perform([look])
                boxes = (look.results?.first?.salientObjects ?? []).map(\.boundingBox)
            }
            guard let first = boxes.first else { return nil }
            let all = boxes.dropFirst().reduce(first) { $0.union($1) }
            return [all.midX, 1 - all.midY]   // Vision counts from the bottom
        }.value
    }
}

extension UIImage {
    /// The square for the lock screen, with the same cut as in the lists.
    func squareCut(focus: CGPoint) -> UIImage {
        let side = min(size.width, size.height)
        guard side > 0, size.width != size.height else { return self }
        let box = CGSize(width: side, height: side)
        return UIGraphicsImageRenderer(size: box).image { _ in draw(in: Picture.placement(of: size, in: box, focus: focus)) }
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
