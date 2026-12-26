import GameController
import UIKit

/// ChuYinTyping keyboard extension.
///
/// Hardware (external) keyboard support on iPadOS:
/// * The controller becomes first responder and receives `UIPress` events
///   in `pressesBegan`, plus fallback `UIKeyCommand`s for arrows/Escape.
/// * Set the iPad's hardware layout to ABC (US); A-Z/0-9/punctuation are
///   then mapped through the Dachen （大千） layout, exactly like
///   Microsoft New Zhuyin on Windows.
/// * When a physical keyboard is connected (`GCKeyboard`), the on-screen
///   keyboard hides and only the candidate bar remains; the bar stays
///   usable by touch, trackpad and mouse.
final class KeyboardViewController: UIInputViewController {
    private let engine = InputEngine()
    private let store = DictionaryStore.shared
    private let candidateBar = CandidateBarView()
    private let softwareKeyboard = SoftwareKeyboardView()
    private let rootStack = UIStackView()
    private var heightConstraint: NSLayoutConstraint?

    private var externalKeyboardConnected = false
    private var keyboardPollTimer: Timer?
    private var lastSpecialHandled: [Int: Date] = [:]
    private var deleteRepeatTimer: Timer?
    private var resetArmTimer: Timer?
    private var resetArmed = false

    // UIKeyboardHIDUsage key codes (layout independent).
    private let hidEscape = 41
    private let hidReturn = 40
    private let hidKeypadEnter = 88
    private let hidBackspace = 42
    private let hidTab = 43
    private let hidSpace = 44
    private let hidRight = 79
    private let hidLeft = 80
    private let hidDown = 81
    private let hidUp = 82

    override var canBecomeFirstResponder: Bool { true }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .secondarySystemBackground

        rootStack.axis = .vertical
        rootStack.spacing = 0
        rootStack.translatesAutoresizingMaskIntoConstraints = false
        rootStack.addArrangedSubview(candidateBar)
        rootStack.addArrangedSubview(softwareKeyboard)
        candidateBar.heightAnchor.constraint(equalToConstant: 52).isActive = true
        view.addSubview(rootStack)
        heightConstraint = rootStack.heightAnchor.constraint(equalToConstant: 52 + 252)
        NSLayoutConstraint.activate([
            rootStack.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            rootStack.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            rootStack.topAnchor.constraint(equalTo: view.topAnchor),
            rootStack.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            heightConstraint!,
        ])

        candidateBar.onCandidateTap = { [weak self] index in
            guard let self else { return }
            self.engine.applySelection(index)
            self.apply(.none)
        }
        candidateBar.onPageChange = { [weak self] page in
            guard let self else { return }
            if !self.engine.candidateOpen { self.engine.openCandidates() }
            self.engine.goToCandidatePage(page)
            self.refresh()
        }
        candidateBar.onModeToggle = { [weak self] in self?.toggleMode() }
        candidateBar.onGlobe = { [weak self] in self?.advanceToNextInputMode() }
        candidateBar.onResetLearn = { [weak self] in self?.handleResetLearn() }
        candidateBar.onPreviewTap = { [weak self] in
            guard let self, self.engine.isComposing else { return }
            self.engine.openCandidates()
            self.refresh()
        }

        softwareKeyboard.onKey = { [weak self] ch in self?.handleSoftwareKey(ch) }
        softwareKeyboard.onSpace = { [weak self] in self?.handleSoftwareSpace() }
        softwareKeyboard.onEnter = { [weak self] in
            guard let self else { return }
            self.apply(self.engine.handleEnter())
        }
        softwareKeyboard.onModeToggle = { [weak self] in self?.toggleMode() }
        softwareKeyboard.onGlobe = { [weak self] in self?.advanceToNextInputMode() }
        softwareKeyboard.onDeleteDown = { [weak self] in self?.startDeleteRepeat() }
        softwareKeyboard.onDeleteUp = { [weak self] in self?.stopDeleteRepeat() }

        // Load the (5.9 MB) frequency dictionary off the main thread.
        store.loadIfNeeded { [weak self] in self?.refresh() }
        refresh()
        updateExternalKeyboardState()
        keyboardPollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.updateExternalKeyboardState()
        }
    }

    deinit {
        keyboardPollTimer?.invalidate()
        deleteRepeatTimer?.invalidate()
        resetArmTimer?.invalidate()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // Note: `textWillChange(_:)` is not an overridable UIInputViewController
        // method in current SDKs, so composition is reset whenever the
        // keyboard (re)appears instead of on host text changes.
        engine.reset()
        clearMarkedText()
        _ = becomeFirstResponder()
        updateExternalKeyboardState()
        refresh()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        engine.reset()
        clearMarkedText()
    }

    // MARK: - External keyboard detection

    private func updateExternalKeyboardState() {
        let connected = GCKeyboard.coalesced != nil
        guard connected != externalKeyboardConnected else { return }
        externalKeyboardConnected = connected
        softwareKeyboard.isHidden = connected
        heightConstraint?.constant = connected ? 52 : 52 + 252
        view.setNeedsLayout()
    }

    // MARK: - Hardware keyboard events

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        for press in presses {
            if handlePress(press) { return }
        }
        super.pressesBegan(presses, with: event)
    }

    override var keyCommands: [UIKeyCommand]? {
        [
            UIKeyCommand(input: "\u{F702}", modifierFlags: [], action: #selector(arrowCommand(_:))),
            UIKeyCommand(input: "\u{F703}", modifierFlags: [], action: #selector(arrowCommand(_:))),
            UIKeyCommand(input: "\u{F700}", modifierFlags: [], action: #selector(arrowCommand(_:))),
            UIKeyCommand(input: "\u{F701}", modifierFlags: [], action: #selector(arrowCommand(_:))),
            UIKeyCommand(input: "\u{1B}", modifierFlags: [], action: #selector(arrowCommand(_:))),
            UIKeyCommand(input: " ", modifierFlags: .control, action: #selector(arrowCommand(_:))),
        ]
    }

    @objc private func arrowCommand(_ sender: UIKeyCommand) {
        // pressesBegan normally wins; this is a fallback in case the event
        // is delivered only as a key command. De-duplicate by key code.
        switch sender.input {
        case "\u{F702}": if claimSpecial(hidLeft) { engine.handleArrowLeft() }
        case "\u{F703}": if claimSpecial(hidRight) { engine.handleArrowRight() }
        case "\u{F700}": if claimSpecial(hidUp) { engine.handleArrowUp() }
        case "\u{F701}": if claimSpecial(hidDown) { engine.handleArrowDown() }
        case "\u{1B}": if claimSpecial(hidEscape) { apply(engine.handleEscape()); return }
        case " ": if claimSpecial(999) { toggleMode() }; return
        default: return
        }
        refresh()
    }

    /// Returns true exactly once per special key press, whichever delivery
    /// path (presses vs key command) arrives first.
    private func claimSpecial(_ code: Int) -> Bool {
        let now = Date()
        if let last = lastSpecialHandled[code], now.timeIntervalSince(last) < 0.35 {
            return false
        }
        lastSpecialHandled[code] = now
        return true
    }

    private func handlePress(_ press: UIPress) -> Bool {
        guard let key = press.key else { return false }
        let flags = key.modifierFlags
        let code = Int(key.keyCode.rawValue)
        // A hardware key event proves a physical keyboard is present, even
        // if GCKeyboard polling has not noticed it yet.
        if !externalKeyboardConnected {
            externalKeyboardConnected = true
            softwareKeyboard.isHidden = true
            heightConstraint?.constant = 52
            view.setNeedsLayout()
        }

        // Shift+Space / Ctrl+Space: toggle Chinese / English (like MSIME).
        if code == hidSpace, flags.contains(.shift) || flags.contains(.control) {
            if claimSpecial(999) { toggleMode() }
            return true
        }
        // Leave system/host shortcuts (Cmd+Space, Ctrl+..., Cmd+Tab...) alone.
        if flags.contains(.control) || flags.contains(.command) {
            return false
        }

        switch code {
        case hidEscape:
            guard claimSpecial(code) else { return true }
            apply(engine.handleEscape())
            return true
        case hidLeft:
            guard claimSpecial(code) else { return true }
            engine.handleArrowLeft(); refresh(); return true
        case hidRight:
            guard claimSpecial(code) else { return true }
            engine.handleArrowRight(); refresh(); return true
        case hidDown:
            guard claimSpecial(code) else { return true }
            engine.handleArrowDown(); refresh(); return true
        case hidUp:
            guard claimSpecial(code) else { return true }
            engine.handleArrowUp(); refresh(); return true
        case hidBackspace where engine.mode == .zhuyin:
            apply(engine.handleBackspace())
            return true
        case hidBackspace:
            textDocumentProxy.deleteBackward()
            return true
        case hidReturn, hidKeypadEnter where engine.mode == .zhuyin:
            apply(engine.handleEnter())
            return true
        case hidReturn, hidKeypadEnter:
            textDocumentProxy.insertText("\n")
            return true
        case hidTab:
            if engine.isComposing {
                engine.openCandidates()
                refresh()
                return true
            }
            return false
        case hidSpace where engine.mode == .zhuyin:
            apply(engine.handleSpace())
            return true
        case hidSpace:
            textDocumentProxy.insertText(" ")
            return true
        default:
            break
        }

        let chars = key.charactersIgnoringModifiers
        guard let first = chars.first, !first.isWhitespace, !first.isNewline,
              first.unicodeScalars.allSatisfy({ $0.value >= 0x20 }) else {
            return false
        }
        if engine.mode == .english {
            if engine.isComposing { apply(engine.handleToggleMode()) }
            textDocumentProxy.insertText(chars)
            syncMarkedText()
            return true
        }
        let ch = first.isLetter ? Character(String(first).lowercased()) : first
        apply(engine.handleKeyCharacter(ch))
        return true
    }

    // MARK: - Software keyboard

    private func handleSoftwareKey(_ ch: Character) {
        if engine.mode == .english {
            if engine.isComposing { apply(engine.handleToggleMode()) }
            textDocumentProxy.insertText(String(ch))
            syncMarkedText()
            return
        }
        apply(engine.handleKeyCharacter(ch))
    }

    private func handleSoftwareSpace() {
        if engine.mode == .english {
            textDocumentProxy.insertText(" ")
            return
        }
        apply(engine.handleSpace())
    }

    private func startDeleteRepeat() {
        if engine.mode == .english {
            textDocumentProxy.deleteBackward()
        } else {
            apply(engine.handleBackspace())
        }
        deleteRepeatTimer?.invalidate()
        deleteRepeatTimer = Timer.scheduledTimer(withTimeInterval: 0.09, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.engine.mode == .english {
                self.textDocumentProxy.deleteBackward()
            } else {
                self.apply(self.engine.handleBackspace())
            }
        }
        // Delay the repeat: restart the timer on a slow cadence first.
        deleteRepeatTimer?.invalidate()
        deleteRepeatTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.deleteRepeatTimer = Timer.scheduledTimer(withTimeInterval: 0.09, repeats: true) { [weak self] _ in
                guard let self else { return }
                if self.engine.mode == .english {
                    self.textDocumentProxy.deleteBackward()
                } else {
                    self.apply(self.engine.handleBackspace())
                }
            }
        }
    }

    private func stopDeleteRepeat() {
        deleteRepeatTimer?.invalidate()
        deleteRepeatTimer = nil
    }

    // MARK: - Actions / host-app sync

    private func toggleMode() {
        apply(engine.handleToggleMode())
    }

    private func apply(_ action: EngineAction) {
        let proxy = textDocumentProxy
        switch action {
        case .commit(let text):
            if !text.isEmpty { proxy.insertText(text) }
            clearMarkedText()
        case .insert(let text):
            proxy.insertText(text)
            syncMarkedText()
        case .deleteBackward:
            proxy.deleteBackward()
            syncMarkedText()
        case .none:
            syncMarkedText()
        }
        refresh()
    }

    private func syncMarkedText() {
        let proxy = textDocumentProxy
        if proxy.isSecureTextEntry == true {
            clearMarkedText()
            return
        }
        let preview = engine.previewText
        if preview.isEmpty {
            clearMarkedText()
        } else {
            proxy.setMarkedText(preview, selectedRange: NSRange(location: preview.utf16.count, length: 0))
        }
    }

    private func clearMarkedText() {
        textDocumentProxy.setMarkedText("", selectedRange: NSRange(location: 0, length: 0))
    }

    private func refresh() {
        let secure = textDocumentProxy.isSecureTextEntry == true
        var model = CandidateBarModel()
        model.preview = secure ? "" : engine.barPreviewText
        model.englishMode = engine.mode == .english
        model.symbolArmed = engine.symbolArmed
        model.secureField = secure
        model.resetArmed = resetArmed
        model.candidateOpen = engine.candidateOpen
        model.selectedGlobal = engine.selectedCandidate
        model.page = engine.candidatePage
        model.pageCount = engine.candidatePageCount()
        let page = engine.candidatesOnCurrentPage()
        model.pageCandidates = page.enumerated().map { offset, text in
            (globalIndex: engine.candidatePage * InputEngine.pageSize + offset, text: text)
        }
        candidateBar.refresh(model)
        softwareKeyboard.setEnglishMode(engine.mode == .english)
    }

    private func handleResetLearn() {
        if resetArmed {
            store.clearLearned()
            resetArmed = false
            resetArmTimer?.invalidate()
        } else {
            resetArmed = true
            resetArmTimer?.invalidate()
            resetArmTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: false) { [weak self] _ in
                self?.resetArmed = false
                self?.refresh()
            }
        }
        refresh()
    }
}
