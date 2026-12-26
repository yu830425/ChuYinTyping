import Foundation

/// Bopomofo syllable helpers: classification, tone handling and the
/// auto-split rules that let users type tone-1 syllables continuously
/// (the next initial/medial/final starts a new syllable).
enum Bopomofo {
    static let initials: Set<Character> = Set("ㄅㄆㄇㄈㄉㄊㄋㄌㄍㄎㄏㄐㄑㄒㄓㄔㄕㄖㄗㄘㄙ")
    static let medials: Set<Character> = Set("ㄧㄨㄩ")
    static let finals: Set<Character> = Set("ㄚㄛㄜㄝㄞㄟㄠㄡㄢㄣㄤㄥㄦ")
    static let toneMarks: Set<Character> = Set("ˊˇˋ˙")

    enum Kind { case initial, medial, final, tone }

    static func kind(of ch: Character) -> Kind? {
        if initials.contains(ch) { return .initial }
        if medials.contains(ch) { return .medial }
        if finals.contains(ch) { return .final }
        if toneMarks.contains(ch) { return .tone }
        return nil
    }

    static func hasTone(_ syllable: String) -> Bool {
        syllable.last.map { toneMarks.contains($0) } ?? false
    }

    static func stripTone(_ syllable: String) -> String {
        guard let last = syllable.last, toneMarks.contains(last) else { return syllable }
        return String(syllable.dropLast())
    }

    /// A partial (no tone yet) that can stand as a tone-1 syllable:
    /// anything beyond a lone initial, plus ㄦ-forms.
    static func isComplete(_ partial: String) -> Bool {
        guard !partial.isEmpty else { return false }
        let chars = Array(partial)
        if chars.count >= 2 { return true }
        // Single symbol: medials/finals can be a syllable （一 ㄧ, 阿 ㄚ, 兒 ㄦ).
        return kind(of: chars[0]) == .medial || kind(of: chars[0]) == .final
    }

    static func hasFinal(_ partial: String) -> Bool {
        partial.contains { finals.contains($0) }
    }

    /// Decide what happens when `symbol` is typed after `partial`.
    enum AppendResult {
        case append          // same syllable
        case newSyllable     // finalize partial as tone-1, start a new one with symbol
        case replaceLast     // partial is a lone initial and symbol is another initial
    }

    static func appendResult(partial: String, symbol: Character) -> AppendResult {
        guard let newKind = kind(of: symbol), !partial.isEmpty else { return .append }
        let lastKind = partial.last.flatMap { kind(of: $0) }
        switch newKind {
        case .initial:
            // ㄅㄉ style: lone initial followed by another initial -> replace.
            if partial.count == 1 && lastKind == .initial { return .replaceLast }
            // A complete syllable followed by an initial starts a new syllable.
            if isComplete(partial) { return .newSyllable }
            return .append
        case .medial:
            // A final followed by a medial starts a new syllable （ㄓㄨㄥ|ㄨ).
            if hasFinal(partial) { return .newSyllable }
            return .append
        case .final:
            // One final per syllable (compounds like ㄧㄠ are medial+final).
            if hasFinal(partial) { return .newSyllable }
            return .append
        case .tone:
            return .append
        }
    }
}
