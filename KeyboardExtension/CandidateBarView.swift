import UIKit

struct CandidateBarModel {
    var preview: String = ""
    /// Candidates on the current page, with their global index.
    var pageCandidates: [(globalIndex: Int, text: String)] = []
    var page: Int = 0
    var pageCount: Int = 0
    var selectedGlobal: Int = 0
    var candidateOpen: Bool = false
    var englishMode: Bool = false
    var symbolArmed: Bool = false
    var secureField: Bool = false
    var resetArmed: Bool = false
}

/// Top bar of the keyboard: composition preview, candidate buttons
/// (9 per page, like Microsoft New Zhuyin), paging, mode toggle,
/// learned-frequency reset and the input-mode switch (globe) key.
final class CandidateBarView: UIView {
    var onCandidateTap: ((Int) -> Void)?
    var onPageChange: ((Int) -> Void)?
    var onModeToggle: (() -> Void)?
    var onGlobe: (() -> Void)?
    var onResetLearn: (() -> Void)?
    var onPreviewTap: (() -> Void)?

    private let previewLabel = UILabel()
    private let scrollView = UIScrollView()
    private let stackView = UIStackView()
    private let prevButton = UIButton(type: .system)
    private let nextButton = UIButton(type: .system)
    private let modeButton = UIButton(type: .system)
    private let resetButton = UIButton(type: .system)
    private let globeButton = UIButton(type: .system)
    private var currentModel = CandidateBarModel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        backgroundColor = .secondarySystemBackground

        previewLabel.font = .preferredFont(forTextStyle: .body)
        previewLabel.adjustsFontForContentSizeCategory = true
        previewLabel.numberOfLines = 1
        previewLabel.lineBreakMode = .byTruncatingHead
        previewLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let tap = UITapGestureRecognizer(target: self, action: #selector(previewTapped))
        previewLabel.addGestureRecognizer(tap)
        previewLabel.isUserInteractionEnabled = true

        stackView.axis = .horizontal
        stackView.spacing = 4
        stackView.alignment = .center
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.addSubview(stackView)

        prevButton.setTitle("‹", for: .normal)
        nextButton.setTitle("›", for: .normal)
        prevButton.titleLabel?.font = .systemFont(ofSize: 22)
        nextButton.titleLabel?.font = .systemFont(ofSize: 22)
        prevButton.addTarget(self, action: #selector(prevTapped), for: .touchUpInside)
        nextButton.addTarget(self, action: #selector(nextTapped), for: .touchUpInside)

        modeButton.titleLabel?.font = .systemFont(ofSize: 14, weight: .medium)
        modeButton.addTarget(self, action: #selector(modeTapped), for: .touchUpInside)

        resetButton.titleLabel?.font = .systemFont(ofSize: 12)
        resetButton.addTarget(self, action: #selector(resetTapped), for: .touchUpInside)

        if #available(iOS 13.0, *) {
            globeButton.setImage(UIImage(systemName: "globe"), for: .normal)
        } else {
            globeButton.setTitle("ABC", for: .normal)
        }
        globeButton.accessibilityLabel = "Switch keyboard"
        globeButton.addTarget(self, action: #selector(globeTapped), for: .touchUpInside)

        let row = UIStackView(arrangedSubviews: [previewLabel, prevButton, scrollView, nextButton, resetButton, modeButton, globeButton])
        row.axis = .horizontal
        row.spacing = 6
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            row.topAnchor.constraint(equalTo: topAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor),
            scrollView.heightAnchor.constraint(equalTo: heightAnchor),
            stackView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            stackView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            stackView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            stackView.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor),
        ])
    }

    func refresh(_ model: CandidateBarModel) {
        currentModel = model

        if model.secureField {
            previewLabel.text = "密碼欄位"
            previewLabel.textColor = .secondaryLabel
        } else if model.preview.isEmpty {
            previewLabel.text = model.symbolArmed ? "` （符號）" : (model.englishMode ? "English" : "豬排注音")
            previewLabel.textColor = .secondaryLabel
        } else {
            previewLabel.text = model.preview + (model.symbolArmed ? " `符號" : "")
            previewLabel.textColor = .label
        }

        modeButton.setTitle(model.englishMode ? "EN" : "中", for: .normal)
        resetButton.setTitle(model.resetArmed ? "確定清除學習?" : "重設學習", for: .normal)
        resetButton.isHidden = model.englishMode

        let hasPages = model.pageCount > 1
        prevButton.isHidden = !hasPages
        nextButton.isHidden = !hasPages
        prevButton.isEnabled = model.page > 0
        nextButton.isEnabled = model.page < model.pageCount - 1

        for view in stackView.arrangedSubviews {
            stackView.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        for (globalIndex, text) in model.pageCandidates {
            let button = UIButton(type: .system)
            let number = globalIndex + 1
            button.setTitle(model.candidateOpen ? "\(number). \(text)" : text, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 17)
            button.contentEdgeInsets = UIEdgeInsets(top: 6, left: 10, bottom: 6, right: 10)
            button.tag = globalIndex
            if globalIndex == model.selectedGlobal && model.candidateOpen {
                button.backgroundColor = .systemBlue
                button.setTitleColor(.white, for: .normal)
                button.layer.cornerRadius = 8
            }
            button.addTarget(self, action: #selector(candidateTapped(_:)), for: .touchUpInside)
            stackView.addArrangedSubview(button)
        }
        scrollView.setContentOffset(.zero, animated: false)
    }

    @objc private func candidateTapped(_ sender: UIButton) { onCandidateTap?(sender.tag) }
    @objc private func prevTapped() { onPageChange?(currentModel.page - 1) }
    @objc private func nextTapped() { onPageChange?(currentModel.page + 1) }
    @objc private func modeTapped() { onModeToggle?() }
    @objc private func globeTapped() { onGlobe?() }
    @objc private func resetTapped() { onResetLearn?() }
    @objc private func previewTapped() { onPreviewTap?() }
}
