import XCTest
@testable import Shadow

/// Pictures: the cut for the banner and the square, storage, and preparation of a photo.
final class PictureTests: PlayerTestCase {
    private func image(_ w: CGFloat, _ h: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format).image { c in UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: w, height: h)) }
    }

    /// The box is always full, and the focus point is as near to the centre as the edges allow.
    func testTheCutFillsTheBoxForEveryShapeAndFocus() {
        for size in [CGSize(width: 1600, height: 900), CGSize(width: 900, height: 1600), CGSize(width: 500, height: 500)] {
            for box in [CGSize(width: 158, height: 158), CGSize(width: 320, height: 180), CGSize(width: 90, height: 160)] {
                for x in [0, 0.3, 0.5, 1] { for y in [0, 0.5, 1] {
                    let r = Picture.placement(of: size, in: box, focus: CGPoint(x: x, y: y))
                    XCTAssertTrue(r.insetBy(dx: -0.01, dy: -0.01).contains(CGRect(origin: .zero, size: box)), "\(size) \(box) \(x) \(y)")
                    XCTAssertEqual(r.width / r.height, size.width / size.height, accuracy: 0.001, "No stretch")
                } }
            }
        }
        let r = Picture.placement(of: CGSize(width: 1600, height: 900), in: CGSize(width: 90, height: 90), focus: CGPoint(x: 0.4, y: 0.5))
        XCTAssertEqual(r.minX + 0.4 * r.width, 45, accuracy: 0.01, "The subject is in the centre")
        XCTAssertEqual(Picture.placement(of: .zero, in: CGSize(width: 9, height: 9), focus: .zero).size, CGSize(width: 9, height: 9))
    }

    func testFocusPointIsAlwaysValid() {
        var clip = makeClip([], duration: 1)
        XCTAssertEqual(clip.focusPoint, CGPoint(x: 0.5, y: 0.5))
        clip.focus = [2, -1]; XCTAssertEqual(clip.focusPoint, CGPoint(x: 1, y: 0))
        clip.focus = [0.1]; XCTAssertEqual(clip.focusPoint, CGPoint(x: 0.5, y: 0.5))
    }

    func testAPhotoBecomesSmall() throws {
        let big = try XCTUnwrap(image(4000, 2000).jpegData(compressionQuality: 0.5))
        XCTAssertEqual(Picture.prepared(big)?.size, CGSize(width: 1600, height: 800))
        let small = try XCTUnwrap(image(300, 200).pngData())
        XCTAssertEqual(Picture.prepared(small)?.size, CGSize(width: 300, height: 200), "A small photo does not grow")
        XCTAssertNil(Picture.prepared(Data("text".utf8)))
    }

    func testLockScreenSquare() {
        XCTAssertEqual(image(1600, 900).squareCut(focus: CGPoint(x: 0.5, y: 0.5)).size, CGSize(width: 900, height: 900))
        XCTAssertEqual(image(50, 50).squareCut(focus: .zero).size, CGSize(width: 50, height: 50))
    }

    func testSetChangeExportAndRemovePictures() throws {
        let clip = try add { $0.artwork = nil; $0.pictures = nil }
        func png(_ w: CGFloat) throws -> Data { try XCTUnwrap(image(w, 90).pngData()) }
        func widths() -> [CGFloat] { library.pictures(clip).map(\.size.width) }
        XCTAssertNil(library.artwork(clip)); XCTAssertEqual(widths(), [])
        try library.setPictures([png(160), png(170), png(180)], for: clip); XCTAssertEqual(widths(), [160, 170, 180], "The order stays")
        let file = try ClipFile.decode(Data(contentsOf: library.export(clip)))
        XCTAssertEqual(file.artwork, try png(160)); XCTAssertEqual(file.pictures, [try png(170), try png(180)])
        try library.save(file); XCTAssertEqual(widths(), [160, 170, 180], "An export opens with all pictures")
        try library.setPictures([png(320)], for: clip); XCTAssertEqual(widths(), [320], "No old picture stays")
        player.load(clip, from: library, autoplay: false); XCTAssertEqual(player.artwork?.size.width, 320)
        try library.setPictures([], for: clip); player.refresh(clip); XCTAssertNil(player.artwork); XCTAssertEqual(widths(), [])
        try library.setPictures(Array(repeating: png(100), count: 9), for: clip); XCTAssertEqual(widths().count, Library.mostPictures)
        library.delete(clip); XCTAssertEqual(widths(), [])
    }
}
