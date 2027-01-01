import Foundation

enum EngineAction {
    case none                       // only refresh composition display
    case commit(String)             // insert text, clear marked text
    case insert(String)             // insert literal text
    case deleteBackward             // forward delete to the host app
}

/// Microsoft-New-Zhuyin-style composition state machine:
///
/// * Type Bopomofo syllables (Dachen layout). A tone key ends a syllable;
///   starting a new initial/medial/final after a complete syllable ends it
///   as tone 1, so whole sentences can be typed without spaces.
/// * Space accepts the top candidate for the current word into the
///   composition area; Enter flushes the whole composition to the app.
/// * ↓/Tab opens the candidate window (9 per page); digits 1-9, ←/→ paging
///   and ↑/↓ selection work there. ← at the end of the composition jumps
///   back to the previous word segment for re-selection (like MSIME).
/// * Esc closes the window, then cancels the whole composition.
/// * Backspace removes characters, then syllables, then un-commits the
///   last segment; in an empty composition it deletes in the host app.
/// * `` ` `` arms symbol mode: the next key inserts full-width punctuation.
/// * A bare Shift tap (down + up, no other key in between) toggles
///   English mode; Shift+any other key never toggles (see
///   `BareShiftTracker` in the keyboard extension).
final class InputEngine {
    enum Mode { case zhuyin, english }

    struct Segment {
        var syllables: [String]
        var text: String
        var candidates: [String]
        var isFallback: Bool = false
    }

    struct Piece {
        var syllables: [String]
        var text: String
        var candidates: [String]
        var isFallback: Bool = false
        var length: Int { syllables.count }
    }

    let layout: ZhuyinLayout
    let store: DictionaryStore

    private(set) var mode: Mode = .zhuyin
    private(set) var partial: String = ""
    private(set) var pending: [String] = []
    private(set) var segments: [Segment] = []
    private(set) var cursorSegment: Int?
    private(set) var candidateOpen = false
    private(set) var candidatePage = 0
    private(set) var selectedCandidate = 0
    private(set) var symbolArmed = false

    static let pageSize = 9

    init(layout: ZhuyinLayout = .dachen, store: DictionaryStore = .shared) {
        self.layout = layout
        self.store = store
    }

    var isComposing: Bool {
        !partial.isEmpty || !pending.isEmpty || !segments.isEmpty || candidateOpen
    }

    func reset() {
        partial = ""
        pending = []
        segments = []
        cursorSegment = nil
        candidateOpen = false
        candidatePage = 0
        selectedCandidate = 0
        symbolArmed = false
    }

    // MARK: - Segmentation (longest-match over the frequency dictionary)

    /// Longest dictionary piece starting at `start`, falling back to the
    /// single syllable itself (shown as Bopomofo) when nothing matches.
    func longestPiece(in syllables: [String], from start: Int = 0) -> Piece {
        let remaining = syllables.count - start
        let maxLen = min(store.maxSyllablesPerEntry, remaining)
        if maxLen >= 1 {
            for len in stride(from: maxLen, through: 1, by: -1) {
                let slice = Array(syllables[start..<(start + len)])
                let candidates = store.candidates(forSyllables: slice)
                if let first = candidates.first {
                    return Piece(syllables: slice, text: first, candidates: candidates)
                }
            }
        }
        let single = syllables[start]
        return Piece(syllables: [single], text: single, candidates: [single], isFallback: true)
    }

    func bestSegmentation(_ syllables: [String]) -> [Piece] {
        var pieces: [Piece] = []
        var index = 0
        while index < syllables.count {
            let piece = longestPiece(in: syllables, from: index)
            pieces.append(piece)
            index += piece.length
        }
        return pieces
    }

    /// Syllables the candidate window operates on: the segment under the
    /// cursor, or the first piece of the pending syllables.
    func targetPiece() -> Piece? {
        if let cursor = cursorSegment, segments.indices.contains(cursor) {
            let seg = segments[cursor]
            return Piece(syllables: seg.syllables, text: seg.text,
                         candidates: seg.candidates, isFallback: seg.isFallback)
        }
        let all = syllablesForEditing()
        guard !all.isEmpty else { return nil }
        return longestPiece(in: all, from: 0)
    }

    func syllablesForEditing() -> [String] {
        pending + (partial.isEmpty ? [] : [partial])
    }

    func windowCandidates() -> [String] {
        targetPiece()?.candidates ?? []
    }

    func candidatePageCount() -> Int {
        let n = windowCandidates().count
        return n == 0 ? 0 : (n + Self.pageSize - 1) / Self.pageSize
    }

    func candidatesOnCurrentPage() -> [String] {
        let all = windowCandidates()
        let start = candidatePage * Self.pageSize
        guard start < all.count else { return [] }
        return Array(all[start..<min(start + Self.pageSize, all.count)])
    }

    func goToCandidatePage(_ page: Int) {
        let pages = candidatePageCount()
        candidatePage = min(max(page, 0), max(pages - 1, 0))
        selectedCandidate = candidatePage * Self.pageSize
    }

    // MARK: - Previews

    /// Clean composition text for the host app's marked text.
    var previewText: String {
        segments.map { $0.text }.joined() + pendingPreviewText()
    }

    /// Preview for the keyboard's own bar (marks the segment being edited).
    var barPreviewText: String {
        let segText = segments.enumerated().map { index, seg in
            index == cursorSegment ? "【\(seg.text)】" : seg.text
        }.joined()
        return segText + pendingPreviewText()
    }

    private func pendingPreviewText() -> String {
        var text = bestSegmentation(pending).map { $0.text }.joined()
        if !partial.isEmpty { text += partial }
        return text
    }

    // MARK: - Raw Bopomofo input

    func inputSymbol(_ symbol: String) {
        guard let sym = symbol.first else { return }
        candidateOpen = false
        selectedCandidate = 0
        candidatePage = 0
        cursorSegment = nil
        symbolArmed = false
        switch Bopomofo.appendResult(partial: partial, symbol: sym) {
        case .append:
            partial += symbol
        case .newSyllable:
            pending.append(partial)
            partial = symbol
        case .replaceLast:
            partial = symbol
        }
    }

    func inputTone(_ tone: String) {
        candidateOpen = false
        selectedCandidate = 0
        candidatePage = 0
        cursorSegment = nil
        symbolArmed = false
        if partial.isEmpty {
            // Tone after a tone-1 syllable applies to that syllable.
            if let last = pending.last, !Bopomofo.hasTone(last) {
                pending[pending.count - 1] = last + tone
            }
            return
        }
        pending.append(partial + tone)
        partial = ""
    }

    /// Entry point for a printable hardware/software key in Zhuyin mode.
    func handleKeyCharacter(_ ch: Character) -> EngineAction {
        if symbolArmed {
            symbolArmed = false
            if let punct = Punctuation.mapping[ch] {
                return isComposing ? .commit(commitAll() + punct) : .insert(punct)
            }
            // Unmapped: fall through and process the key normally.
        }
        if candidateOpen, let n = ch.wholeNumberValue, (1...9).contains(n) {
            selectByNumber(n)
            return .none
        }
        if ch == "`" {
            symbolArmed = true
            return .none
        }
        if let tone = layout.tone(forKey: ch) {
            inputTone(tone)
            return .none
        }
        if let symbol = layout.symbol(forKey: ch) {
            inputSymbol(symbol)
            return .none
        }
        let literal = String(ch)
        if isComposing {
            return .commit(commitAll() + literal)
        }
        return .insert(literal)
    }

    // MARK: - Space / Enter / Backspace / Escape

    func handleSpace() -> EngineAction {
        if symbolArmed {
            symbolArmed = false
            return .none
        }
        if candidateOpen {
            applySelection(selectedCandidate)
            return .none
        }
        if !partial.isEmpty || !pending.isEmpty {
            if !partial.isEmpty {
                pending.append(partial)
                partial = ""
            }
            let piece = longestPiece(in: pending, from: 0)
            segments.append(Segment(syllables: piece.syllables, text: piece.text,
                                    candidates: piece.candidates, isFallback: piece.isFallback))
            pending.removeFirst(piece.length)
            cursorSegment = nil
            return .none
        }
        if !segments.isEmpty {
            return .commit(commitAll())
        }
        return .insert(" ")
    }

    func handleEnter() -> EngineAction {
        symbolArmed = false
        if candidateOpen {
            applySelection(selectedCandidate)
        }
        if isComposing {
            return .commit(commitAll())
        }
        return .insert("\n")
    }

    func handleBackspace() -> EngineAction {
        symbolArmed = false
        if candidateOpen {
            candidateOpen = false
            return .none
        }
        if cursorSegment != nil {
            cursorSegment = nil
            return .none
        }
        if !partial.isEmpty {
            partial.removeLast()
            return .none
        }
        if !pending.isEmpty {
            var last = pending.removeLast()
            if Bopomofo.hasTone(last) { last = Bopomofo.stripTone(last) }
            if !last.isEmpty { _ = last.popLast() }
            if !last.isEmpty { partial = last }
            return .none
        }
        if !segments.isEmpty {
            let seg = segments.removeLast()
            pending = seg.syllables
            return .none
        }
        return .deleteBackward
    }

    func handleEscape() -> EngineAction {
        if symbolArmed {
            symbolArmed = false
            return .none
        }
        if candidateOpen {
            candidateOpen = false
            candidatePage = 0
            selectedCandidate = 0
            return .none
        }
        if isComposing {
            reset()
        }
        return .none
    }

    // MARK: - Candidate window & arrows

    func openCandidates() {
        if cursorSegment == nil && !partial.isEmpty {
            pending.append(partial)
            partial = ""
        }
        guard let target = targetPiece(), !target.candidates.isEmpty else { return }
        candidateOpen = true
        if let cursor = cursorSegment, segments.indices.contains(cursor),
           let idx = target.candidates.firstIndex(of: segments[cursor].text) {
            selectedCandidate = idx
        } else {
            selectedCandidate = 0
        }
        candidatePage = selectedCandidate / Self.pageSize
    }

    func selectByNumber(_ n: Int) {
        let global = candidatePage * Self.pageSize + (n - 1)
        guard global < windowCandidates().count else { return }
        applySelection(global)
    }

    /// Apply the candidate at `globalIndex` to the current target: updates
    /// the cursor segment in place, or commits a new segment at the end.
    func applySelection(_ globalIndex: Int) {
        if cursorSegment == nil && !partial.isEmpty {
            pending.append(partial)
            partial = ""
        }
        guard let target = targetPiece(), target.candidates.indices.contains(globalIndex) else {
            candidateOpen = false
            return
        }
        let chosen = target.candidates[globalIndex]
        if let cursor = cursorSegment, segments.indices.contains(cursor) {
            segments[cursor].text = chosen
            segments[cursor].isFallback = false
        } else {
            segments.append(Segment(syllables: target.syllables, text: chosen,
                                    candidates: target.candidates, isFallback: target.isFallback))
            let drop = min(target.length, pending.count)
            if drop > 0 { pending.removeFirst(drop) }
            cursorSegment = nil
        }
        candidateOpen = false
        candidatePage = 0
        selectedCandidate = 0
    }

    func handleArrowDown() {
        if !candidateOpen {
            openCandidates()
            return
        }
        let count = windowCandidates().count
        if count > 0 {
            selectedCandidate = min(selectedCandidate + 1, count - 1)
            candidatePage = selectedCandidate / Self.pageSize
        }
    }

    func handleArrowUp() {
        if !candidateOpen {
            openCandidates()
            return
        }
        if selectedCandidate > 0 {
            selectedCandidate -= 1
            candidatePage = selectedCandidate / Self.pageSize
        }
    }

    func handleArrowLeft() {
        if candidateOpen {
            if candidatePage > 0 {
                candidatePage -= 1
                selectedCandidate = candidatePage * Self.pageSize
            }
            return
        }
        if cursorSegment == nil {
            if pending.isEmpty && partial.isEmpty && !segments.isEmpty {
                cursorSegment = segments.count - 1
                openCandidates()
            }
            return
        }
        if let cursor = cursorSegment, cursor > 0 {
            cursorSegment = cursor - 1
            openCandidates()
        }
    }

    func handleArrowRight() {
        if candidateOpen {
            let pages = candidatePageCount()
            if candidatePage < pages - 1 {
                candidatePage += 1
                selectedCandidate = candidatePage * Self.pageSize
            }
            return
        }
        if let cursor = cursorSegment {
            if cursor < segments.count - 1 {
                cursorSegment = cursor + 1
                openCandidates()
            } else {
                cursorSegment = nil
            }
        }
    }

    // MARK: - Mode toggle

    func handleToggleMode() -> EngineAction {
        if mode == .zhuyin {
            let text = isComposing ? commitAll() : ""
            mode = .english
            return text.isEmpty ? .none : .commit(text)
        }
        mode = .zhuyin
        return .none
    }

    // MARK: - Commit

    /// Resolve everything into final text, learn the chosen words, reset.
    func commitAll() -> String {
        if !partial.isEmpty {
            pending.append(partial)
            partial = ""
        }
        if !pending.isEmpty {
            for piece in bestSegmentation(pending) {
                segments.append(Segment(syllables: piece.syllables, text: piece.text,
                                        candidates: piece.candidates, isFallback: piece.isFallback))
            }
            pending = []
        }
        let text = segments.map { $0.text }.joined()
        for seg in segments where !seg.isFallback {
            store.learn(word: seg.text)
        }
        reset()
        return text
    }
}
