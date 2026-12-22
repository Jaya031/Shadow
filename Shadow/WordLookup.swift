import Foundation
import NaturalLanguage

enum WordLookup {
    /// "Don’t," becomes "don't". Used for glossary keys. Keep in step with `norm` in tools/shadowclip.py.
    static func normalise(_ raw: String) -> String {
        raw.lowercased().replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "‘", with: "'")
            .trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
    }

    /// The word as shown to the reader: original capitals, no outer punctuation.
    static func display(_ raw: String) -> String {
        raw.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
    }

    static func lemma(_ word: String) -> String? {
        let tagger = NLTagger(tagSchemes: [.lemma])
        tagger.string = word
        tagger.setLanguage(.english, range: word.startIndex..<word.endIndex)
        return tagger.tag(at: word.startIndex, unit: .word, scheme: .lemma).0?.rawValue.lowercased()
    }

    static func find(_ raw: String, in glossary: [String: Gloss]) -> Gloss? {
        let key = normalise(raw)
        if let hit = glossary[key] { return hit }
        if key.hasSuffix("'s"), let hit = glossary[String(key.dropLast(2))] { return hit }
        for base in [lemma(key)].compactMap({ $0 }) + stems(key) {
            if let hit = glossary[base] { return hit }
        }
        return nil
    }

    /// Simple endings. NLTagger often gives no base form for a single word without its sentence.
    private static func stems(_ word: String) -> [String] {
        let endings = [("ies", "y"), ("ied", "y"), ("es", ""), ("s", ""), ("ed", ""), ("ed", "e"), ("ing", ""), ("ing", "e")]
        return endings.flatMap { ending, new -> [String] in
            guard word.hasSuffix(ending), word.count > ending.count + (new == "y" ? 1 : 2) else { return [] }
            let stem = String(word.dropLast(ending.count))
            // "stopped" and "running" double the last letter.
            let doubled = new.isEmpty && ending != "s" && stem.count > 3 && stem.last == stem.dropLast().last
            return [stem + new] + (doubled ? [String(stem.dropLast())] : [])
        }
    }

    static func googleURL(_ raw: String) -> URL? {
        var parts = URLComponents(string: "https://www.google.com/search")
        parts?.queryItems = [URLQueryItem(name: "q", value: "\(display(raw)) meaning")]
        return parts?.url
    }
}
