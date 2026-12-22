import XCTest
@testable import Shadow

/// A clean library in a temporary folder and a player with default settings for every test.
@MainActor class PlayerTestCase: XCTestCase {
    var library: Library!
    var player: Player { .shared }

    override func setUp() async throws {
        player.unload()
        player.resetSettings()
        library = Library(root: URL.temporaryDirectory.appending(path: UUID().uuidString))
    }

    override func tearDown() async throws {
        player.unload()
        player.resetSettings()
        try? FileManager.default.removeItem(at: library.root)
    }

    static func exampleFile() throws -> ClipFile {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "Example", withExtension: "shadowclip"))
        var file = try ClipFile.decode(Data(contentsOf: url))
        file.clip.id = UUID().uuidString
        return file
    }

    @discardableResult
    func add(_ title: String = "Clip", _ edit: (inout ClipFile) -> Void = { _ in }) throws -> Clip {
        var file = try Self.exampleFile()
        file.clip.title = title
        edit(&file)
        return try library.save(file)
    }

    /// Waits until a condition is true. Fails after `seconds`.
    func until(_ what: String, _ seconds: Double = 6, _ test: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
        let deadline = Date.now.addingTimeInterval(seconds)
        while !test() {
            if Date.now > deadline { return XCTFail("Not reached: \(what). Time \(player.time) of \(player.duration), playing \(player.isPlaying), clip \(player.clip?.title ?? "none"), line \(player.activeLine ?? -1)", file: file, line: line) }
            try await Task.sleep(for: .milliseconds(15))
        }
    }

    func pause(_ seconds: Double) async throws { try await Task.sleep(for: .seconds(seconds)) }
}

func word(_ t: String, _ s: Double, _ e: Double) -> Word { Word(t: t, s: s, e: e) }

func makeClip(_ lines: [(Double, Double)], duration: Double) -> Clip {
    Clip(id: UUID().uuidString, title: "T", speaker: "", accent: "", source: "", audioExt: "m4a", duration: duration,
         lines: lines.map { Line(start: $0.0, end: $0.1, words: [word("w", $0.0, $0.1)]) }, glossary: [:])
}
