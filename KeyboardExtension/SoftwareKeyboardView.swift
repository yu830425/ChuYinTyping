import UIKit

/// On-screen Dachen keyboard, shown only when no external (hardware)
/// keyboard is connected. Every button sends the same physical key
/// character that a hardware key would produce, so the engine path is
/// identical for touch, mouse/trackpad and hardware typing.
final class SoftwareKeyboardView: UIView {
    var onKey: ((Character) -> Void)?
    var onSpace: (() -> Void)?
    var onEnter: (() -> Void)?
    var onDeleteDown: (() -> Void)?
    var onDeleteUp: (() -> Void)?
    var onModeToggle: (() -> Void)?
    var onGlobe: (() -> Void)?

    private let modeButton = UIButton(type: .system)
    private var keyByTag: [Int: Character] = [:]

    // (physical key, bopomofo label) — Dachen Standard rows.
    private static let rows: [[(Character, String)]] = [
        [("1", "ㄅ"), ("2", "ㄉ"), ("3", "ˇ"), ("4", "ˋ"), ("5", "ㄓ"), ("6", "ˊ"),
         ("7", "˙"), ("8", "ㄚ"), ("9", "ㄞ"), ("0", "ㄢ"), ("-", "ㄦ")],
        [("q", "ㄆ"), ("w", "ㄊ"), ("e", "ㄍ"), ("r", "ㄐ"), ("t", "ㄔ"), ("y", "ㄗ"),
         ("u", "ㄧ"), ("i", "ㄛ"), ("o", "ㄜ"), ("p", "ㄣ")],
        [("a", "ㄇ"), ("s", "ㄋ"), ("d", "ㄎ"), ("f", "ㄑ"), ("g", "ㄕ"), ("h", "ㄘ"),
         ("j", "ㄨ"), ("k", "ㄜ"), ("l", "ㄠ"), (";", "ㄤ")],
        [("z", "ㄈ"), ("x", "ㄌ"), ("c", "ㄏ"), ("v", "ㄒ"), ("b", "ㄖ"), ("n", "ㄙ"),
         ("m", "ㄩ"), (",", "ㄝ"), (".", "ㄡ"), ("/", "ㄥ")],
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
        modeButton.setTitle(english ? "EN" : "中", for: .normal)
    }

    private func setup() {
        backgroundColor = .secondarySystemBackground
        let root = UIStackView()
        root.axis = .vertical
        root.spacing = 5
        root.distribution = .fillEqually
        root.translatesAutoresizingMaskIntoConstraints = false
        addSubview(root)
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            root.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            root.topAnchor.constraint(equalTo: topAnchor, constant: 5),
            root.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5),
        ])

        for rowKeys in Self.rows {
            let row = UIStackView()
            row.axis = .horizontal
            row.spacing = 4
            row.distribution = .fillEqually
            for (key, label) in rowKeys {
                let button = makeKeyButton(title: "\(label)\n\(key)")
                button.tag = Int(key.unicodeScalars.first?.value ?? 0)
                keyByTag[button.tag] = key
                button.accessibilityLabel = "\(label) (\(key))"
                button.addTarget(self, action: #selector(keyTapped(_:)), for: .touchUpInside)
                row.addArrangedSubview(button)
            }
            root.addArrangedSubview(row)
        }

        // Bottom row: mode / symbol / space / delete / enter / globe
        let bottom = UIStackView()
        bottom.axis = .horizontal
        bottom.spacing = 4

        modeButton.setTitle("中", for: .normal)
        styleSpecial(modeButton)
        modeButton.addTarget(self, action: #selector(modeTapped), for: .touchUpInside)

        let symbolButton = makeKeyButton(title: "` 符號")
        symbolButton.tag = 96 // "`" (grave accent)
        keyByTag[96] = "`"
        symbolButton.addTarget(self, action: #selector(keyTapped(_:)), for: .touchUpInside)

        let spaceButton = makeKeyButton(title: "空白鍵 （選字）")
        spaceButton.addTarget(self, action: #selector(spaceTapped), for: .touchUpInside)

        let deleteButton = makeKeyButton(title: "刪除")
        deleteButton.addTarget(self, action: #selector(deleteDown), for: .touchDown)
        deleteButton.addTarget(self, action: #selector(deleteUp), for: .touchUpInside)
        deleteButton.addTarget(self, action: #selector(deleteUp), for: .touchUpOutside)
        deleteButton.addTarget(self, action: #selector(deleteUp), for: .touchCancel)

        let enterButton = makeKeyButton(title: "換行/上屏")
        enterButton.addTarget(self, action: #selector(enterTapped), for: .touchUpInside)

        let globeButton = UIButton(type: .system)
        styleSpecial(globeButton)
        if #available(iOS 13.0, *) {
            globeButton.setImage(UIImage(systemName: "globe"), for: .normal)
        } else {
            globeButton.setTitle("ABC", for: .normal)
        }
        globeButton.accessibilityLabel = "Switch keyboard"
        globeButton.addTarget(self, action: #selector(globeTapped), for: .touchUpInside)

        for view in [modeButton, symbolButton, spaceButton, deleteButton, enterButton, globeButton] {
            bottom.addArrangedSubview(view)
        }
        spaceButton.widthAnchor.constraint(equalTo: bottom.widthAnchor, multiplier: 0.34).isActive = true
        root.addArrangedSubview(bottom)
    }

    private func makeKeyButton(title: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.numberOfLines = 2
        button.titleLabel?.textAlignment = .center
        button.titleLabel?.font = .systemFont(ofSize: 16, weight: .medium)
        button.backgroundColor = .systemBackground
        button.setTitleColor(.label, for: .normal)
        button.layer.cornerRadius = 6
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOpacity = 0.12
        button.layer.shadowOffset = CGSize(width: 0, height: 1)
        button.layer.shadowRadius = 1
        return button
    }

    private func styleSpecial(_ button: UIButton) {
        button.backgroundColor = .systemGray5
        button.layer.cornerRadius = 6
    }

    @objc private func keyTapped(_ sender: UIButton) {
        guard let ch = keyByTag[sender.tag] else { return }
        onKey?(ch)
    }

    @objc private func spaceTapped() { onSpace?() }
    @objc private func enterTapped() { onEnter?() }
    @objc private func deleteDown() { onDeleteDown?() }
    @objc private func deleteUp() { onDeleteUp?() }
    @objc private func modeTapped() { onModeToggle?() }
    @objc private func globeTapped() { onGlobe?() }
}
