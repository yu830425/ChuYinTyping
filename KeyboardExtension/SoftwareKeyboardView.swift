import UIKit

/// On-screen keyboard built to mirror the native iPad landscape keyboard
/// geometry (wide edge keys, bottom row with globe / symbol / space /
/// dismiss), while the letter keys keep the Dachen （大千） physical
/// positions so touch and hardware typing share one engine path:
///
/// ```
/// ⇥ | 1 2 3 4 5 6 7 8 9 0 - | ⌫
/// ABC/注音 | Q W E R T Y U I O P | ⏎
/// ⇧ | A S D F G H J K L ; | ⇧
/// ⇧ | Z X C V B N M , . / | ⇧
/// 🌐 | .?123 | 候選↓ | Space | ⌫ | ⌄
///
/// The ⇧ keys toggle Chinese/English on release (bare-Shift), matching
/// the hardware keyboard. Symbol mode stays on the .?123 key.
/// ```
final class SoftwareKeyboardView: UIView {
    var onKey: ((Character) -> Void)?
    var onSpace: (() -> Void)?
    var onEnter: (() -> Void)?
    var onDeleteDown: (() -> Void)?
    var onDeleteUp: (() -> Void)?
    var onModeToggle: (() -> Void)?
    var onGlobe: (() -> Void)?
    var onTab: (() -> Void)?
    var onDismiss: (() -> Void)?

    /// Wide second-row-left key: switches ABC （英文） / 注音 like the native key.
    private let modeButton = UIButton(type: .system)
    private var keyByTag: [Int: Character] = [:]

    // (physical key, bopomofo label) per physical row — Dachen Standard.
    private static let numberRow: [(Character, String)] = [
        ("1", "ㄅ"), ("2", "ㄉ"), ("3", "ˇ"), ("4", "ˋ"), ("5", "ㄓ"), ("6", "ˊ"),
        ("7", "˙"), ("8", "ㄚ"), ("9", "ㄞ"), ("0", "ㄢ"), ("-", "ㄦ"),
    ]
    private static let qRow: [(Character, String)] = [
        ("q", "ㄆ"), ("w", "ㄊ"), ("e", "ㄍ"), ("r", "ㄐ"), ("t", "ㄔ"), ("y", "ㄗ"),
        ("u", "ㄧ"), ("i", "ㄛ"), ("o", "ㄜ"), ("p", "ㄣ"),
    ]
    private static let aRow: [(Character, String)] = [
        ("a", "ㄇ"), ("s", "ㄋ"), ("d", "ㄎ"), ("f", "ㄑ"), ("g", "ㄕ"), ("h", "ㄘ"),
        ("j", "ㄨ"), ("k", "ㄜ"), ("l", "ㄠ"), (";", "ㄤ"),
    ]
    private static let zRow: [(Character, String)] = [
        ("z", "ㄈ"), ("x", "ㄌ"), ("c", "ㄏ"), ("v", "ㄒ"), ("b", "ㄖ"), ("n", "ㄙ"),
        ("m", "ㄩ"), (",", "ㄝ"), (".", "ㄡ"), ("/", "ㄥ"),
    ]

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    func setEnglishMode(_ english: Bool) {
        // Like the native key: while typing Zhuyin it offers "ABC",
        // while in English it offers "注音".
        modeButton.setTitle(english ? "注音" : "ABC", for: .normal)
    }

    // MARK: - Colors (native-like, adapts to Dark Mode)

    private var keyBackground: UIColor {
        UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.25, green: 0.25, blue: 0.26, alpha: 1)
                : .white
        }
    }

    private var keyboardBackground: UIColor {
        UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.12, green: 0.12, blue: 0.13, alpha: 1)
                : UIColor(red: 0.82, green: 0.83, blue: 0.86, alpha: 1)
        }
    }

    // MARK: - Setup

    private func setup() {
        backgroundColor = keyboardBackground

        let root = UIStackView()
        root.axis = .vertical
        root.spacing = 6
        root.distribution = .fillEqually
        root.translatesAutoresizingMaskIntoConstraints = false
        addSubview(root)
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            root.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            root.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            root.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
        ])

        // Row 1: Tab | 1…- | Delete
        let tabButton = makeSpecialButton(title: "⇥", accessibility: "候選窗 (Tab)")
        tabButton.addTarget(self, action: #selector(tabTapped), for: .touchUpInside)
        let deleteTop = makeDeleteButton(accessibility: "刪除")
        root.addArrangedSubview(makeRow(
            buttons: [tabButton] + Self.numberRow.map { makeZhuyinButton($0) } + [deleteTop],
            weights: [1.4] + Array(repeating: 1.0, count: Self.numberRow.count) + [1.4]
        ))

        // Row 2: ABC/注音 | Q…P | Return
        modeButton.setTitle("ABC", for: .normal)
        styleButton(modeButton, fontSize: 17)
        modeButton.accessibilityLabel = "中英文切換"
        modeButton.addTarget(self, action: #selector(modeTapped), for: .touchUpInside)
        let enterButton = makeSpecialButton(title: "⏎", accessibility: "換行/上屏")
        enterButton.addTarget(self, action: #selector(enterTapped), for: .touchUpInside)
        root.addArrangedSubview(makeRow(
            buttons: [modeButton] + Self.qRow.map { makeZhuyinButton($0) } + [enterButton],
            weights: [1.6] + Array(repeating: 1.0, count: Self.qRow.count) + [1.6]
        ))

        // Row 3: Shift | A…; | Shift  (bare-Shift toggles Chinese/English)
        root.addArrangedSubview(makeRow(
            buttons: [makeShiftButton()] + Self.aRow.map { makeZhuyinButton($0) } + [makeShiftButton()],
            weights: [1.6] + Array(repeating: 1.0, count: Self.aRow.count) + [1.6]
        ))

        // Row 4: Shift | Z…/ | Shift
        root.addArrangedSubview(makeRow(
            buttons: [makeShiftButton()] + Self.zRow.map { makeZhuyinButton($0) } + [makeShiftButton()],
            weights: [1.6] + Array(repeating: 1.0, count: Self.zRow.count) + [1.6]
        ))

        // Bottom row: 🌐 | .?123 | 候選↓ | Space | ⌫ | ⌄
        let globeButton = UIButton(type: .system)
        styleButton(globeButton, fontSize: 17)
        if #available(iOS 13.0, *) {
            globeButton.setImage(UIImage(systemName: "globe"), for: .normal)
        } else {
            globeButton.setTitle("ABC", for: .normal)
        }
        globeButton.accessibilityLabel = "Switch keyboard"
        globeButton.addTarget(self, action: #selector(globeTapped), for: .touchUpInside)

        let symbolButton = makeSpecialButton(title: ".?123", accessibility: "全形符號")
        symbolButton.titleLabel?.font = .systemFont(ofSize: 16, weight: .medium)
        symbolButton.tag = 96 // "`" (grave accent) arms symbol mode
        keyByTag[96] = "`"
        symbolButton.addTarget(self, action: #selector(keyTapped(_:)), for: .touchUpInside)

        let candidateButton = makeSpecialButton(title: "候選 ↓", accessibility: "開啟候選窗")
        candidateButton.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        candidateButton.addTarget(self, action: #selector(tabTapped), for: .touchUpInside)

        let spaceButton = makeSpecialButton(title: "空白鍵", accessibility: "空白鍵（選字）")
        spaceButton.titleLabel?.font = .systemFont(ofSize: 15)
        spaceButton.addTarget(self, action: #selector(spaceTapped), for: .touchUpInside)

        let deleteBottom = makeDeleteButton(accessibility: "刪除")
        let dismissButton = UIButton(type: .system)
        styleButton(dismissButton, fontSize: 19)
        if #available(iOS 13.0, *) {
            dismissButton.setImage(UIImage(systemName: "keyboard.chevron.compact.down"), for: .normal)
        } else {
            dismissButton.setTitle("⌄", for: .normal)
        }
        dismissButton.accessibilityLabel = "收起鍵盤"
        dismissButton.addTarget(self, action: #selector(dismissTapped), for: .touchUpInside)

        root.addArrangedSubview(makeRow(
            buttons: [globeButton, symbolButton, candidateButton, spaceButton, deleteBottom, dismissButton],
            weights: [1.3, 1.3, 1.3, 4.6, 1.3, 1.3]
        ))
    }

    // MARK: - Row factory (manual width-ratio constraints, native spacing)

    private func makeRow(buttons: [UIButton], weights: [CGFloat]) -> UIView {
        let row = UIView()
        row.backgroundColor = .clear
        for button in buttons {
            button.translatesAutoresizingMaskIntoConstraints = false
            row.addSubview(button)
        }
        var constraints: [NSLayoutConstraint] = []
        constraints.append(buttons[0].leadingAnchor.constraint(equalTo: row.leadingAnchor))
        constraints.append(buttons[buttons.count - 1].trailingAnchor.constraint(equalTo: row.trailingAnchor))
        for button in buttons {
            constraints.append(button.topAnchor.constraint(equalTo: row.topAnchor))
            constraints.append(button.bottomAnchor.constraint(equalTo: row.bottomAnchor))
        }
        for index in 1..<buttons.count {
            constraints.append(buttons[index].leadingAnchor.constraint(
                equalTo: buttons[index - 1].trailingAnchor, constant: 6))
            constraints.append(buttons[index].widthAnchor.constraint(
                equalTo: buttons[0].widthAnchor,
                multiplier: weights[index] / weights[0]))
        }
        NSLayoutConstraint.activate(constraints)
        return row
    }

    // MARK: - Button factories

    private func styleButton(_ button: UIButton, fontSize: CGFloat) {
        button.backgroundColor = keyBackground
        button.setTitleColor(.label, for: .normal)
        button.tintColor = .label
        button.titleLabel?.font = .systemFont(ofSize: fontSize, weight: .medium)
        button.layer.cornerRadius = 9
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOpacity = 0.18
        button.layer.shadowOffset = CGSize(width: 0, height: 1)
        button.layer.shadowRadius = 0
    }

    private func makeSpecialButton(title: String, accessibility: String) -> UIButton {
        let button = UIButton(type: .system)
        styleButton(button, fontSize: 21)
        button.setTitle(title, for: .normal)
        button.accessibilityLabel = accessibility
        return button
    }

    private func makeShiftButton() -> UIButton {
        // Bare-Shift toggles Chinese/English on *release*, exactly like
        // the hardware keyboard (see BareShiftTracker in the controller).
        let button = makeSpecialButton(title: "⇧", accessibility: "中英文切換 (Shift)")
        button.addTarget(self, action: #selector(shiftUpTapped), for: .touchUpInside)
        return button
    }

    private func makeDeleteButton(accessibility: String) -> UIButton {
        let button = makeSpecialButton(title: "⌫", accessibility: accessibility)
        button.addTarget(self, action: #selector(deleteDown), for: .touchDown)
        button.addTarget(self, action: #selector(deleteUp), for: .touchUpInside)
        button.addTarget(self, action: #selector(deleteUp), for: .touchUpOutside)
        button.addTarget(self, action: #selector(deleteUp), for: .touchCancel)
        return button
    }

    private func makeZhuyinButton(_ pair: (Character, String)) -> UIButton {
        let (key, label) = pair
        let button = UIButton(type: .system)
        button.backgroundColor = keyBackground
        button.layer.cornerRadius = 9
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOpacity = 0.18
        button.layer.shadowOffset = CGSize(width: 0, height: 1)
        button.layer.shadowRadius = 0

        // Native style: small physical key on top, large Zhuyin below.
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineSpacing = 1
        let title = NSMutableAttributedString(string: "\(key)\n\(label)", attributes: [
            .font: UIFont.systemFont(ofSize: 21, weight: .medium),
            .foregroundColor: UIColor.label,
            .paragraphStyle: paragraph,
        ])
        title.addAttributes([
            .font: UIFont.systemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: UIColor.secondaryLabel,
        ], range: NSRange(location: 0, length: 1))
        button.setAttributedTitle(title, for: .normal)
        button.titleLabel?.numberOfLines = 2

        button.tag = Int(key.unicodeScalars.first?.value ?? 0)
        keyByTag[button.tag] = key
        button.accessibilityLabel = "\(label) (\(key))"
        button.addTarget(self, action: #selector(keyTapped(_:)), for: .touchUpInside)
        return button
    }

    // MARK: - Actions

    @objc private func keyTapped(_ sender: UIButton) {
        guard let ch = keyByTag[sender.tag] else { return }
        onKey?(ch)
    }

    @objc private func spaceTapped() { onSpace?() }
    @objc private func enterTapped() { onEnter?() }
    @objc private func deleteDown() { onDeleteDown?() }
    @objc private func deleteUp() { onDeleteUp?() }
    @objc private func modeTapped() { onModeToggle?() }
    @objc private func shiftUpTapped() { onModeToggle?() }
    @objc private func globeTapped() { onGlobe?() }
    @objc private func tabTapped() { onTab?() }
    @objc private func dismissTapped() { onDismiss?() }
}
