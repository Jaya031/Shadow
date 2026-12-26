import CoreGraphics
import Foundation

struct Word: Codable, Hashable, Sendable {
    var t: String   // text, with its punctuation
    var s: Double   // start, seconds
    var e: Double   // end, seconds

    /// How much of the word has been spoken at `time`, from 0 to 1.
    func progress(at time: Double) -> Double {
        guard e > s else { return time >= s ? 1 : 0 }
        return min(1, max(0, (time - s) / (e - s)))
    }
}

struct Line: Codable, Hashable, Sendable {
    var start: Double
    var end: Double
    var words: [Word]
    /// How the line sounds in connected speech, Google style: "leh·mee **tel**·yoo". Bold marks stress.
    var sounds: String?
    /// The ID of the role that says this line, the tone of voice, and what the speaker really means.
    var who: String?
    var tone: String?
    var means: String?
    var text: String { words.map(\.t).joined(separator: " ") }
}

struct Gloss: Codable, Hashable, Sendable {
    var pos: String
    var meaning: String
    var synonyms: [String]
    var sounds: String?
}

/// A person in a scene, with notes for someone who plays this part.
struct Role: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    /// A small square picture of the face.
    var photo: Data?
    var about: String?
    var feels: String?
    var wants: String?
    var speaks: String?
}

/// Where a scene comes from and what happens in it.
struct SceneInfo: Codable, Hashable, Sendable {
    var show: String?
    var season: Int?
    var episode: Int?
    var title: String?
    var place: String?
    var before: String?
    var situation: String?
    var tone: String?

    /// "Name of the show · Season 1, Episode 2"
    var label: String {
        let number = [season.map { "Season \($0)" }, episode.map { "Episode \($0)" }].compactMap(\.self).joined(separator: ", ")
        return [show ?? "", number].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// Lines that one person says before another person speaks.
struct Turn: Hashable, Sendable {
    var who: String?
    var lines: ClosedRange<Int>
}

/// "**luhn**·duhn" with real bold.
func soundsText(_ raw: String) -> AttributedString {
    (try? AttributedString(markdown: raw, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(raw)
}

/// A part of a clip that the listener selected, from the first word to the last word.
struct Chunk: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var start: Double
    var end: Double
    var text: String

    init(from a: Word, to b: Word, in clip: Clip) {
        let low = min(a.s, b.s), high = max(a.e, b.e)
        start = low
        end = high
        text = clip.lines.flatMap(\.words).filter { $0.s >= low - 0.001 && $0.e <= high + 0.001 }.map(\.t).joined(separator: " ")
    }

    func contains(_ w: Word) -> Bool { w.s >= start - 0.001 && w.e <= end + 0.001 }

    /// A little room on both sides, because measured word times are not exact.
    func playRange(duration: Double) -> ClosedRange<Double> {
        let from = max(0, start - 0.06)
        return from...max(from + 0.1, min(duration, end + 0.1))
    }
}

struct Clip: Codable, Identifiable, Hashable, Sendable {
    var version = 1
    var id: String
    var title: String
    var speaker: String
    var accent: String
    var source: String
    var audioExt: String
    var duration: Double
    var lines: [Line]
    var glossary: [String: Gloss]
    var roles: [Role]?
    var scene: SceneInfo?
    /// The centre of the subject in the picture: x and y from 0 to 1, from the top left. Every cut keeps this point in view.
    var focus: [Double]?

    /// The focus point belongs to the first picture only.
    var withoutFocus: Clip { var copy = self; copy.focus = nil; return copy }

    var focusPoint: CGPoint {
        guard let focus, focus.count == 2 else { return CGPoint(x: 0.5, y: 0.5) }
        return CGPoint(x: min(1, max(0, focus[0])), y: min(1, max(0, focus[1])))
    }

    func role(_ id: String?) -> Role? { roles?.first { $0.id == id } }

    /// The roles that have at least one line, in the order of the file.
    var cast: [Role] {
        let speaking = Set(lines.compactMap(\.who))
        return (roles ?? []).filter { speaking.contains($0.id) }
    }
    var canRolePlay: Bool { cast.count >= 2 }

    var turns: [Turn] {
        var out: [Turn] = []
        for i in lines.indices {
            if let last = out.last, last.who == lines[i].who { out[out.count - 1].lines = last.lines.lowerBound...i }
            else { out.append(Turn(who: lines[i].who, lines: i...i)) }
        }
        return out
    }

    /// Where a turn starts to play: a moment before its first word, but never inside the line before it.
    func turnStart(_ turn: Turn) -> Double {
        let i = turn.lines.lowerBound
        return min(lines[i].start, max(i > 0 ? lines[i - 1].end : 0, lines[i].start - 0.15))
    }

    /// The last line that has started at `time`. Nil before the first line.
    func lineIndex(at time: Double) -> Int? {
        var low = 0, high = lines.count
        while low < high {
            let mid = (low + high) / 2
            if lines[mid].start <= time { low = mid + 1 } else { high = mid }
        }
        return low == 0 ? nil : low - 1
    }

    /// Where a repeat of line `i` stops: a short tail after the line, but never inside the next line.
    func loopEnd(of i: Int) -> Double {
        let tail = lines[i].end + 0.25
        let limit = i + 1 < lines.count ? max(lines[i].end, lines[i + 1].start) : duration
        return min(tail, limit)
    }

    /// Invalid times would crash or freeze the player, so such a file is refused.
    func checkTimes() throws {
        guard duration > 0, duration <= 86_400 else { throw ImportError.damaged("The length is not valid.") }   // also false for NaN
        let limit = 0...(duration + 0.5)
        var previous = 0.0
        for line in lines {
            guard limit.contains(line.start), limit.contains(line.end), line.end >= line.start, line.start >= previous,
                  line.words.allSatisfy({ limit.contains($0.s) && limit.contains($0.e) && $0.e >= $0.s })
            else { throw ImportError.damaged("The times of the lyrics are not valid.") }
            previous = line.start
        }
    }

    var hasSounds: Bool { lines.contains { $0.sounds != nil } }

    /// Shown on the Lock Screen and in Control Centre.
    var subtitle: String { [accentInfo.map { "\($0.flag) \($0.name)" } ?? "", speaker].filter { !$0.isEmpty }.joined(separator: " · ") }
}

/// The contents of a `.shadowclip` file: one binary property list.
struct ClipFile: Codable, Sendable {
    var clip: Clip
    var audio: Data
    var artwork: Data?
    /// More pictures of the scene, after the artwork.
    var pictures: [Data]?

    static func decode(_ data: Data) throws -> ClipFile {
        let file = try PropertyListDecoder().decode(ClipFile.self, from: data)
        guard UUID(uuidString: file.clip.id) != nil else { throw ImportError.damaged("The clip has no valid ID.") }
        guard file.clip.audioExt.range(of: "^[A-Za-z0-9]{1,5}$", options: .regularExpression) != nil else {
            throw ImportError.damaged("The audio type is not valid.")
        }
        guard !file.audio.isEmpty else { throw ImportError.damaged("It has no audio.") }
        try file.clip.checkTimes()
        return file
    }

    func encoded() throws -> Data {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try encoder.encode(self)
    }
}

enum ImportError: LocalizedError {
    case damaged(String), noAudio, unreadable(String)
    var errorDescription: String? {
        switch self {
        case .damaged(let why): "This clip file is damaged. \(why)"
        case .noAudio: "There is no audio file for these lyrics. Select the audio file and the lyrics file together."
        case .unreadable(let name): "The app cannot read \(name)."
        }
    }
}

func timeText(_ seconds: Double) -> String {
    let s = Int(max(0, seconds.isFinite ? seconds : 0))
    return String(format: "%d:%02d", s / 60, s % 60)
}
