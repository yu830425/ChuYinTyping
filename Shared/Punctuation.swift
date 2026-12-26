import Foundation

/// Full-width punctuation entered after the `` ` `` (grave) symbol key,
/// like Microsoft New Zhuyin / McBopomofo (` + key). Keys that are Zhuyin
/// finals in Dachen ( , . / ; ) become punctuation in symbol mode.
enum Punctuation {
    static let mapping: [Character: String] = [
        ",": "，", ".": "。", "/": "、", ";": "；", ":": "：",
        "?": "？", "!": "！", "'": "’", "\"": "”",
        "[": "「", "]": "」", "{": "『", "}": "』",
        "(": "（", ")": "）", "<": "《", ">": "》",
        "-": "－", "=": "＝", "\\": "＼", "|": "｜",
        "`": "·", "~": "～", "@": "＠", "#": "＃",
        "$": "￥", "%": "％", "^": "⋯", "&": "＆", "*": "＊", "_": "＿",
        "1": "１", "2": "２", "3": "３", "4": "４", "5": "５",
        "6": "６", "7": "７", "8": "８", "9": "９", "0": "０",
    ]

    /// English-mode sentence punctuation converted to full-width, as
    /// Microsoft New Zhuyin does by default.
    static let sentenceFinals: [Character: String] = [
        ",": "，", ".": "。", "?": "？", "!": "！", ";": "；", ":": "：",
    ]
}
