import Foundation

/// One dictionary entry: a word and its corpus frequency
/// (McBopomofo `phrase.occ` counts, baked into dictionary.tsv).
struct DictionaryEntry {
    let word: String
    let frequency: Int
}

/// Loads Resources/dictionary.tsv (word \\t reading \\t frequency), derived
/// from McBopomofo's BPMFBase/BPMFMappings + phrase.occ (MIT, see
/// LICENSES/McBopomofo-MIT.txt; regenerate with Tools/build_dictionary.py).
///
/// File order inside each reading group is already frequency-descending;
/// runtime sorting only re-applies the user's learned-frequency boost.
final class DictionaryStore {
    static let shared = DictionaryStore()

    private var byReading: [String: [DictionaryEntry]] = [:]
    private(set) var isLoaded = false
    private(set) var maxSyllablesPerEntry = 1

    /// Learned counts (like Microsoft New Zhuyin's 自訂/動態詞頻）, persisted in
    /// the keyboard extension's own UserDefaults (no full access required).
    private let learnedKey = "ChuYinTyping.learnedCounts"
    private(set) var learnedCounts: [String: Int] = [:]

    private init() {
        learnedCounts = UserDefaults.standard.dictionary(forKey: learnedKey) as? [String: Int] ?? [:]
    }

    func loadIfNeeded(bundle: Bundle = .main, completion: (() -> Void)? = nil) {
        if isLoaded { completion?(); return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            self.load(bundle: bundle)
            DispatchQueue.main.async { completion?() }
        }
    }

    func load(bundle: Bundle) {
        guard !isLoaded else { return }
        guard let url = bundle.url(forResource: "dictionary", withExtension: "tsv"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            isLoaded = true
            return
        }
        var map: [String: [DictionaryEntry]] = [:]
        map.reserveCapacity(140_000)
        var maxSyllables = 1
        text.enumerateLines { line, _ in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count == 3, let freq = Int(fields[2]) else { return }
            let reading = String(fields[1])
            maxSyllables = max(maxSyllables, reading.split(separator: " ").count)
            map[reading, default: []].append(DictionaryEntry(word: String(fields[0]), frequency: freq))
        }
        byReading = map
        maxSyllablesPerEntry = maxSyllables
        isLoaded = true
    }

    func hasEntries(forSyllables syllables: [String]) -> Bool {
        !byReading[key(for: syllables)]?.isEmpty ?? false
    }

    /// Candidates for an exact syllable sequence, best first.
    /// Effective score = corpus frequency boosted by the user's own
    /// selection history (McBopomofo-style frequency, dynamically learned).
    func candidates(forSyllables syllables: [String], limit: Int = 200) -> [String] {
        guard let entries = byReading[key(for: syllables)] else { return [] }
        let ranked = entries.enumerated().map { index, entry in
            (word: entry.word, score: effectiveScore(freq: entry.frequency, learned: learnedCounts[entry.word] ?? 0), order: index)
        }
        return ranked
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.order < $1.order }
            .prefix(limit)
            .map { $0.word }
    }

    func effectiveScore(freq: Int, learned: Int) -> Double {
        guard learned > 0 else { return Double(freq) }
        return Double(max(freq, 1)) * Double(1 + learned * 3) + Double(learned * 10)
    }

    /// Record that the user picked `word`; raises its future candidate rank.
    func learn(word: String) {
        guard !word.isEmpty else { return }
        learnedCounts[word, default: 0] += 1
        UserDefaults.standard.set(learnedCounts, forKey: learnedKey)
    }

    func clearLearned() {
        learnedCounts = [:]
        UserDefaults.standard.removeObject(forKey: learnedKey)
    }

    private func key(for syllables: [String]) -> String {
        syllables.joined(separator: " ")
    }
}
