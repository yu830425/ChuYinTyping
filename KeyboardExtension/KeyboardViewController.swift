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
    private var bareShiftTracker = BareShiftTracker()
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
    private let hidLeftShift = 225
    private let hidRightShift = 229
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
        heightConstraint = rootStack.heightAnchor.constraint(equalToConstant: 52 + 272)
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
        softwareKeyboard.onTab = { [weak self] in
            guard let self, self.engine.isComposing else { return }
            self.engine.openCandidates()
            self.refresh()
        }
        softwareKeyboard.onDismiss = { [weak self] in
            self?.handleDismissKey()
        }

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
        bareShiftTracker.reset()
        _ = becomeFirstResponder()
        installHardwareShiftTracking()
        updateExternalKeyboardState()
        refresh()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        engine.reset()
        clearMarkedText()
        // A Shift still held when the keyboard goes away must not toggle
        // on its later release.
        bareShiftTracker.reset()
        GCKeyboard.coalesced?.keyboardInput?.keyChangedHandler = nil
    }

    // MARK: - External keyboard detection

    private func updateExternalKeyboardState() {
        let connected = GCKeyboard.coalesced != nil
        guard connected != externalKeyboardConnected else { return }
        externalKeyboardConnected = connected
        softwareKeyboard.isHidden = connected
        heightConstraint?.constant = connected ? 52 : 52 + 272
        view.setNeedsLayout()
        if connected { installHardwareShiftTracking() }
    }

    /// Bare-Shift mode toggling needs the Shift key's own down/up events.
    /// `UIPressesEvent` may not deliver a modifier-only press, while
    /// `GCKeyboard` reports every key (including Shift itself). Install
    /// that handler too; both sources feed the same `BareShiftTracker`,
    /// whose set-based down/up handling makes duplicate delivery from
    /// the two paths toggle exactly once.
    private func installHardwareShiftTracking() {
        guard let keyboard = GCKeyboard.coalesced?.keyboardInput else { return }
        keyboard.keyChangedHandler = { [weak self] _, _, keyCode, isPressed in
            guard let self else { return }
            if Thread.isMainThread {
                self.handleKeyDownUpForShiftTracking(keyCode: keyCode, isPressed: isPressed)
            } else {
                DispatchQueue.main.async { [weak self] in
                    self?.handleKeyDownUpForShiftTracking(keyCode: keyCode, isPressed: isPressed)
                }
            }
        }
    }

    private func handleKeyDownUpForShiftTracking(keyCode: GCKeyCode, isPressed: Bool) {
        // Compare raw values and map onto the canonical HID codes used by
        // the UIPress path, so both sources drive the same tracker entries.
        let gcCode = Int(keyCode.rawValue)
        if gcCode == Int(GCKeyCode.leftShift.rawValue) {
            handleShiftKeyDownUp(code: hidLeftShift, isPressed: isPressed)
        } else if gcCode == Int(GCKeyCode.rightShift.rawValue) {
            handleShiftKeyDownUp(code: hidRightShift, isPressed: isPressed)
        } else if isPressed {
            bareShiftTracker.otherKeyDown(gcCode)
        } else {
            bareShiftTracker.otherKeyUp(gcCode)
        }
    }

    private func handleShiftKeyDownUp(code: Int, isPressed: Bool) {
        if isPressed {
            bareShiftTracker.shiftDown(code)
        } else if bareShiftTracker.shiftUp(code) {
            toggleMode()
        }
    }

    // MARK: - Hardware keyboard events

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        for press in presses {
            if handlePress(press) { return }
        }
        super.pressesBegan(presses, with: event)
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        // A bare Shift toggles here, on release, if no other key was
        // pressed while it was held. Releases already handled via
        // GCKeyboard are no-ops in the tracker, so this never toggles twice.
        var consumedShift = false
        for press in presses {
            guard let key = press.key else { continue }
            let code = Int(key.keyCode.rawValue)
            if code == hidLeftShift || code == hidRightShift {
                handleShiftKeyDownUp(code: code, isPressed: false)
                consumedShift = true
            } else {
                bareShiftTracker.otherKeyUp(code)
            }
        }
        if !consumedShift { super.pressesEnded(presses, with: event) }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        bareShiftTracker.reset()
        super.pressesCancelled(presses, with: event)
    }

    override var keyCommands: [UIKeyCommand]? {
        [
            UIKeyCommand(input: "\u{F702}", modifierFlags: [], action: #selector(arrowCommand(_:))),
            UIKeyCommand(input: "\u{F703}", modifierFlags: [], action: #selector(arrowCommand(_:))),
            UIKeyCommand(input: "\u{F700}", modifierFlags: [], action: #selector(arrowCommand(_:))),
            UIKeyCommand(input: "\u{F701}", modifierFlags: [], action: #selector(arrowCommand(_:))),
            UIKeyCommand(input: "\u{1B}", modifierFlags: [], action: #selector(arrowCommand(_:))),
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

        // Bare Shift alone toggles Chinese / English, on key *release*
        // (see BareShiftTracker). The Shift press itself does nothing yet;
        // consuming it here keeps a tapped Shift from reaching the host app.
        if code == hidLeftShift || code == hidRightShift {
            bareShiftTracker.shiftDown(code)
            return true
        }
        // Any other key pressed while Shift is down makes this a Shift
        // *combination* (Shift+letter, Shift+Space, Shift+Tab, ...), which
        // must never toggle the mode — it keeps its normal function below.
        // This also cancels when Ctrl/Cmd joins afterwards.
        bareShiftTracker.otherKeyDown(code)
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
            // Shift combinations are ordinary typing here (capitals,
            // shifted symbols), never a mode toggle: honour the shifted
            // character instead of the modifier-stripped one.
            let text = flags.contains(.shift) && !key.characters.isEmpty ? key.characters : chars
            textDocumentProxy.insertText(text)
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

    /// Bottom-right dismiss key (native ⌄): first commits any composition
    /// so nothing is lost, then asks the system to hide the keyboard.
    private func handleDismissKey() {
        if engine.isComposing {
            apply(.commit(engine.commitAll()))
        }
        super.dismissKeyboard()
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

/// Detects a "bare Shift" tap — Shift pressed and released with no other
/// key pressed in between — which is the Chinese/English mode toggle.
///
/// Toggling happens only in `shiftUp`, never on the way down, and any
/// other key going down while Shift is held (or already being held when
/// Shift goes down) cancels the candidate. So Shift combinations such as
/// Shift+letter (capitals), Shift+Space, Shift+Tab, Shift+digits or
/// Shift+arrows can never accidentally flip the mode, in either direction.
///
/// Events may arrive from both `GCKeyboard` and `UIPressesEvent`, and a
/// held key may auto-repeat its down event: all of that is idempotent
/// here (set membership), so a single tap still toggles exactly once.
private struct BareShiftTracker {
    private var downShiftCodes: Set<Int> = []
    private var heldOtherCodes: Set<Int> = []
    private var cancelled = false

    mutating func shiftDown(_ code: Int) {
        guard !downShiftCodes.contains(code) else { return }
        if downShiftCodes.isEmpty {
            // Fresh candidate; poisoned if another key is already held
            // (e.g. letter held first, then Shift joined in).
            cancelled = !heldOtherCodes.isEmpty
        }
        downShiftCodes.insert(code)
    }

    /// Returns true exactly once, when the last held Shift is released
    /// and nothing else was pressed in between.
    mutating func shiftUp(_ code: Int) -> Bool {
        guard downShiftCodes.contains(code) else { return false }
        downShiftCodes.remove(code)
        guard downShiftCodes.isEmpty else { return false }
        defer { cancelled = false }
        return !cancelled
    }

    mutating func otherKeyDown(_ code: Int) {
        heldOtherCodes.insert(code)
        if !downShiftCodes.isEmpty { cancelled = true }
    }

    mutating func otherKeyUp(_ code: Int) {
        heldOtherCodes.remove(code)
    }

    mutating func reset() {
        downShiftCodes.removeAll()
        heldOtherCodes.removeAll()
        cancelled = false
    }
}
