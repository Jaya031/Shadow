import Foundation

/// Reads .lrc, .srt and .vtt text into timed lines.
/// These formats usually time whole lines, so word times are estimated from word length.
enum SubtitleParser {
    static func parse(_ text: String, ext: String, duration: Double) -> [Line] {
        let clean = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{FEFF}", with: "")
        let lines = ext.lowercased() == "lrc" ? lrc(clean, duration: duration) : cues(clean)
        return duration > 0 ? lines.filter { $0.start < duration } : lines   // nothing to play after the end of the audio
    }

    static func spread(_ text: String, from start: Double, to end: Double) -> [Word] {
        let parts = text.split(whereSeparator: \.isWhitespace).map(String.init)
        let weights = parts.map { Double($0.count) + 1 }
        let total = weights.reduce(0, +)
        var t = start
        return zip(parts, weights).map { part, weight in
            let e = t + (end - start) * weight / total
            defer { t = e }
            return Word(t: part, s: t, e: e)
        }
    }

    private static func lrc(_ text: String, duration: Double) -> [Line] {
        let stamp = /\[(\d+):(\d+(?:[.:]\d+)?)\]/
        let wordStamp = /<\d+:\d+(?:[.:]\d+)?>/
        var entries: [(Double, String)] = []
        for row in text.split(separator: "\n") {
            let stamps = row.matches(of: stamp)
            guard let last = stamps.last else { continue }
            let body = row[last.range.upperBound...].replacing(wordStamp, with: "").trimmingCharacters(in: .whitespaces)
            for m in stamps {
                let sec = Double(m.2.replacingOccurrences(of: ":", with: ".")) ?? 0
                entries.append(((Double(m.1) ?? 0) * 60 + sec, body))
            }
        }
        entries.sort { $0.0 < $1.0 }
        return entries.enumerated().compactMap { i, entry in
            guard !entry.1.isEmpty else { return nil }
            let next = i + 1 < entries.count ? entries[i + 1].0 : max(duration, entry.0 + 1)
            // Speech rarely runs slower than about 0.6 s per word, so a long gap stays a gap.
            let words = Double(entry.1.split(separator: " ").count)
            let end = max(entry.0 + 0.1, min(next, entry.0 + words * 0.6 + 0.6))
            return Line(start: entry.0, end: end, words: spread(entry.1, from: entry.0, to: end))
        }
    }

    private static func cues(_ text: String) -> [Line] {
        let arrow = /((?:\d+:)?\d+:\d+[.,]\d+)\s*-->\s*((?:\d+:)?\d+:\d+[.,]\d+)/
        let tag = /<[^>]+>|\{\\[^}]*\}/   // <i> and {\an8}
        let blocks = text.replacing(/\n[ \t]+(?=\n)/, with: "\n")   // a "blank" row can hold spaces
        return blocks.components(separatedBy: "\n\n").compactMap { block in
            let rows = block.split(separator: "\n")
            guard let i = rows.firstIndex(where: { $0.contains(arrow) }), let m = rows[i].firstMatch(of: arrow) else { return nil }
            let body = rows[(i + 1)...].joined(separator: " ").replacing(tag, with: "")
                .replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
                .replacingOccurrences(of: "&nbsp;", with: " ").replacingOccurrences(of: "&amp;", with: "&").trimmingCharacters(in: .whitespaces)
            let start = seconds(m.1), end = seconds(m.2)
            guard !body.isEmpty, end > start else { return nil }
            return Line(start: start, end: end, words: spread(body, from: start, to: end))
        }.sorted { $0.start < $1.start }
    }

    private static func seconds(_ s: Substring) -> Double {
        s.replacingOccurrences(of: ",", with: ".").split(separator: ":").reduce(0) { $0 * 60 + (Double($1) ?? 0) }
    }
}
