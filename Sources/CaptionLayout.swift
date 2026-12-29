import Foundation
import NaturalLanguage

// Display boundaries only. A sentence is not evidence of a speaker change.
// The original English and source text remain unchanged in the translation state.
enum CaptionLayout {
    static let maximumCharacters = 220

    static func sections(_ english: String) -> [String] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = english
        tokenizer.setLanguage(.english)
        var result: [String] = []
        // Preserve gaps too: unusual punctuation/whitespace must not silently
        // drop text merely because the tokenizer didn't include it in a token.
        var cursor = english.startIndex
        tokenizer.enumerateTokens(in: english.startIndex..<english.endIndex) { range, _ in
            if cursor < range.lowerBound { result += bounded(english[cursor..<range.lowerBound]) }
            result += bounded(english[range])
            cursor = range.upperBound
            return true
        }
        if cursor < english.endIndex { result += bounded(english[cursor...]) }
        return result
    }

    static func latestSections(_ english: String) -> [String] {
        Array(sections(english).suffix(2))
    }

    private static func bounded(_ text: Substring) -> [String] {
        var remaining = text[...]
        var result: [String] = []
        while !remaining.isEmpty {
            let limit = remaining.index(remaining.startIndex, offsetBy: maximumCharacters, limitedBy: remaining.endIndex) ?? remaining.endIndex
            var end = limit
            if limit < remaining.endIndex {
                // Prefer a word boundary, while still bounding unpunctuated CJK
                // or a single long token with no whitespace.
                let candidates = remaining[..<limit]
                if let space = candidates.lastIndex(where: \.isWhitespace),
                   remaining.distance(from: remaining.startIndex, to: space) >= maximumCharacters / 2 {
                    end = remaining.index(after: space)
                }
            }
            let piece = remaining[..<end].trimmingCharacters(in: .whitespacesAndNewlines)
            if !piece.isEmpty { result.append(piece) }
            remaining = remaining[end...]
        }
        return result
    }
}
