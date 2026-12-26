import Foundation

/// Physical-key layouts. v1 ships Dachen Standard （大千傳統）, the layout used
/// by Microsoft New Zhuyin （微軟新注音） and macOS/iOS Traditional Chinese.
/// Keys are matched by the character a US-layout hardware keyboard produces
/// (lower-cased), so set the iPad's hardware layout to ABC (US) in
/// Settings > General > Keyboard > Hardware Keyboard.
enum ZhuyinLayout: String {
    case dachen = "dachen"

    /// Bopomofo symbol for a physical key, or nil if the key is a tone key /
    /// unmapped in this layout.
    func symbol(forKey key: Character) -> String? {
        switch self {
        case .dachen: return Self.dachenSymbols[key]
        }
    }

    /// Tone mark for a physical key (tone keys sit on the number row in
    /// Dachen). Tone 1 (no mark) is produced by Space while composing.
    func tone(forKey key: Character) -> String? {
        switch self {
        case .dachen: return Self.dachenTones[key]
        }
    }

    // MARK: - Dachen Standard （大千傳統 / 微軟標準）

    /// 聲母 + 介母 + 韻母. Source: vChewing arrangement reference
    /// (Dachen Standard table).
    static let dachenSymbols: [Character: String] = [
        // 聲母 (initials), left / middle columns
        "1": "ㄅ", "q": "ㄆ", "a": "ㄇ", "z": "ㄈ",
        "2": "ㄉ", "w": "ㄊ", "s": "ㄋ", "x": "ㄌ",
        "e": "ㄍ", "d": "ㄎ", "c": "ㄏ",
        "r": "ㄐ", "f": "ㄑ", "v": "ㄒ",
        "5": "ㄓ", "t": "ㄔ", "g": "ㄕ", "b": "ㄖ",
        "y": "ㄗ", "h": "ㄘ", "n": "ㄙ",
        // 介母 (medials)
        "u": "ㄧ", "j": "ㄨ", "m": "ㄩ",
        // 韻母 (finals)
        "8": "ㄚ", "i": "ㄛ", "k": "ㄜ", ",": "ㄝ",
        "9": "ㄞ", "o": "ㄟ", "l": "ㄠ", ".": "ㄡ",
        "0": "ㄢ", "p": "ㄣ", ";": "ㄤ", "/": "ㄥ",
        "-": "ㄦ",
    ]

    /// 調號： 2聲=6, 3聲=3, 4聲=4, 輕聲=7 (1聲 = 空白鍵 while composing).
    static let dachenTones: [Character: String] = [
        "6": "ˊ",
        "3": "ˇ",
        "4": "ˋ",
        "7": "˙",
    ]
}
