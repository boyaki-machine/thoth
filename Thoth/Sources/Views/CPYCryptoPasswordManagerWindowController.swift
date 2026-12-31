//
//  CPYCryptoPasswordManagerWindowController.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2018 Clipy Project.
//

import Cocoa

// MARK: - Key Action

/// 指紋パスワード管理のキー操作の判定（純粋関数）
enum FingerprintPasswordKeyAction: Equatable {
    case toggleReveal
    case generate
    case transfer
    case receive

    static func action(character: String?, modifiers: NSEvent.ModifierFlags) -> FingerprintPasswordKeyAction? {
        guard modifiers.intersection([.command, .shift, .option, .control]) == .command else { return nil }
        switch character {
        case "y": return .toggleReveal
        case "g": return .generate
        case "k": return .transfer
        case "r": return .receive
        default:  return nil
        }
    }
}

// MARK: - View Controller

/// 指紋パスワード（暗号化・復号に使う固定パスワード）の登録・更新と、ほかの Mac との受け渡しを行うシート。
/// 開くときに Touch ID 認証を行い、成功した場合のみ現在のパスワードを読み込む。
///
/// パスワードは伏せ字で出し、⌘Y の間だけ平文にする（30 秒または非アクティブで伏せ字に戻る）。
/// QR コードは「ほかの Mac に渡す…」を押したときだけ作る。
///
/// 呼び出し元（ファイル暗号化ウィンドウ）が明確なため、独立ウィンドウではなく
/// `presentAsSheet` によるシート（モーダル）として表示する。
final class CPYCryptoPasswordManagerViewController: NSViewController {

    private enum Layout {
        static let width: CGFloat = 500
        /// 長いパスワードを平文で確かめるときの、最大の行数
        static let maxLines = 3
        /// 折り返しの幅。欄の幅（全体から余白・項目名・👁 を引いた残り）に合わせる
        static let wrapWidth: CGFloat = 316
    }

    /// 伏せ字の欄と平文の欄。どちらか一方だけを見せ、切り替えるときに中身を移す
    let maskedField = NSSecureTextField()
    let plainField = ConcealingTextField()
    let revealButton = NSButton()
    private let generateButton = NSButton()
    private let giveButton = NSButton()
    private let receiveButton = NSButton()
    private let cancelButton = NSButton()
    let saveButton = PrimaryActionButton()
    let transferView = PasswordTransferView()
    private(set) lazy var transferCard = makeTransferCard()
    /// ほかの Mac から受け取った直後だけ出す案内
    let receivedRow = NSStackView()
    let statusLabel = DialogLayout.note()

    /// Touch ID 認証が完了したか（未認証では保存も受け取りもできない）
    private(set) var isAuthenticated = false
    /// 開いた鍵。入力に 30 秒以上かかっても保存できるよう、画面を出している間だけ持つ
    private var vaultSession: SecureVaultSession?
    private(set) var isRevealed = false
    /// 平文の欄の高さ。編集できる欄は中身に合わせて伸びないため、行数から決める
    private lazy var plainHeight = plainField.heightAnchor.constraint(equalToConstant: 0)
    private lazy var autoMask = AutoHideTimer { [weak self] in self?.setRevealed(false) }
    private lazy var hintController = ShortcutHintController { [weak self] in self?.shortcutHints ?? [] }
    private var keyEventMonitor: Any?
    private var screenLockObserver: ScreenLockObserver?

    var password: String { isRevealed ? plainField.stringValue : maskedField.stringValue }

    override func loadView() {
        view = NSView()
        setupUI()
        updateControls()
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        // パスワードを平文で出せる画面なので、画面共有・収録には載せない
        view.window?.sharingType = .none
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        // 生成や受け取りのシートを閉じて戻ったときに、もう一度認証から始めない
        guard keyEventMonitor == nil else { return }
        hintController.attach(to: view.window)
        keyEventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, event.window === self.view.window else { return event }
            return self.handleKey(event) ? nil : event
        }
        screenLockObserver = ScreenLockObserver { [weak self] in
            self?.view.window?.cancelSheets()
            self?.closeSelf()
        }
        authenticateAndLoad()
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        screenLockObserver = nil
        hintController.detach()
        if let monitor = keyEventMonitor { NSEvent.removeMonitor(monitor) }
        keyEventMonitor = nil
        vaultSession = nil
        transferView.close()
        setRevealed(false)
        maskedField.stringValue = ""
    }

    override func cancelOperation(_ sender: Any?) {
        closeSelf()
    }

    /// シート（presentAsSheet）の場合は dismiss、独立ウィンドウの場合は close する
    @objc private func closeSelf() {
        if presentingViewController != nil {
            presentingViewController?.dismiss(self)
        } else {
            view.window?.performClose(self)
        }
    }

    // MARK: - Authentication

    private func authenticateAndLoad() {
        showStatus(L10n.cryptoFingerprintReason, isError: false)
        let service = AppEnvironment.current.secureMenuService
        service.authenticate(reason: L10n.cryptoFingerprintReason) { [weak self] success in
            guard let self = self else { return }
            // 認証 UI が完全に閉じてから前面に戻すため少し遅延させる
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                NSApp.activate(ignoringOtherApps: true)
                self?.view.window?.makeKeyAndOrderFront(nil)
            }
            guard success else {
                self.showStatus(L10n.cryptoFingerprintFailed, isError: true)
                return
            }
            self.unlock(password: service.loadCryptoPassword() ?? "")
            self.vaultSession = service.holdVaultSession()
        }
    }

    /// 認証が済んだあと、登録済みのパスワードを伏せ字で出す
    func unlock(password: String) {
        isAuthenticated = true
        setPassword(password)
        showStatus("", isError: false)
        updateControls()
        view.window?.makeFirstResponder(maskedField)
    }

    // MARK: - Display

    private func updateControls() {
        let isFilled = !password.isEmpty
        [maskedField, plainField, revealButton, receiveButton].forEach { $0.isEnabled = isAuthenticated }
        giveButton.isEnabled = isAuthenticated && isFilled
        saveButton.isEnabled = isAuthenticated && isFilled
    }

    func showStatus(_ message: String, isError: Bool) {
        statusLabel.stringValue = message
        statusLabel.textColor = isError ? .systemRed : .secondaryLabelColor
        statusLabel.isHidden = message.isEmpty
        resizeWindowToFitContent()
    }

    private func setPassword(_ password: String) {
        maskedField.stringValue = isRevealed ? "" : password
        plainField.stringValue = isRevealed ? password : ""
        updatePlainHeight()
        passwordDidChange()
    }

    /// 長いパスワードは 3 行まで折り返して見せる
    private func updatePlainHeight() {
        guard let cell = plainField.cell else { return }
        let lineHeight = NSLayoutManager().defaultLineHeight(for: plainField.font ?? .systemFont(ofSize: NSFont.systemFontSize))
        let wrapped = cell.cellSize(forBounds: NSRect(x: 0, y: 0, width: Layout.wrapWidth, height: .greatestFiniteMagnitude))
        plainHeight.constant = min(max(ceil(wrapped.height), maskedField.intrinsicContentSize.height),
                                   ceil(lineHeight * CGFloat(Layout.maxLines)) + 6)
        plainHeight.isActive = true
    }

    /// 出している QR コードを入力欄に合わせる
    private func passwordDidChange() {
        if transferView.isShowingCode, !transferView.show(password) { transferView.close() }
        updateControls()
    }

    /// 平文と伏せ字を切り替える。入力の途中なら、入力を続けられるように移る
    func setRevealed(_ revealed: Bool) {
        autoMask.stop()
        guard revealed != isRevealed else { return }
        let isEditing = (isRevealed ? plainField : maskedField).currentEditor() != nil
        let current = password
        isRevealed = revealed
        // 見えていない側に値を残さない
        maskedField.stringValue = revealed ? "" : current
        plainField.stringValue = revealed ? current : ""
        maskedField.isHidden = revealed
        plainField.isHidden = !revealed
        updatePlainHeight()
        revealButton.image = NSImage(systemSymbolName: revealed ? "eye.slash" : "eye", accessibilityDescription: nil)
        if revealed { autoMask.start() }
        resizeWindowToFitContent()
        if isEditing { view.window?.makeFirstResponder(revealed ? plainField : maskedField) }
    }

    // MARK: - Actions

    @objc private func toggleReveal() {
        guard isAuthenticated else { return }
        setRevealed(!isRevealed)
    }

    @objc func toggleTransfer() {
        guard isAuthenticated else { return }
        guard !transferView.isShowingCode else { return transferView.close() }
        guard transferView.show(password) else {
            showStatus(password.isEmpty ? L10n.cryptoErrorEmptyPassword : L10n.transferTooLong, isError: true)
            return
        }
        transferCard.isHidden = true
        receivedRow.isHidden = true
        resizeWindowToFitContent()
    }

    @objc private func saveAction() {
        guard isAuthenticated else { return }
        guard !password.isEmpty else {
            showStatus(L10n.cryptoErrorEmptyPassword, isError: true)
            return
        }
        // 登録処理を行い、成功したらシートを閉じる
        if AppEnvironment.current.secureMenuService.saveCryptoPassword(password) {
            closeSelf()
        } else {
            showStatus(L10n.cryptoErrorFailed, isError: true)
        }
    }

    /// パスワード生成をシートとして表示する（呼び出し元が明確なためモーダル）
    @objc private func openPasswordGenerator() {
        presentAsSheet(CPYPasswordGeneratorViewController())
    }

    /// カメラで QR を読み取り、パスワード欄に反映する
    @objc private func openCameraScanner() {
        guard isAuthenticated else { return }
        transferView.close()
        let scanner = CPYCameraQRScannerViewController()
        scanner.onScan = { [weak self] in self?.receive($0) }
        presentAsSheet(scanner)
    }

    /// 受け取ったパスワードを欄に入れる。保存は「登録・更新」で利用者が確定する
    func receive(_ password: String) {
        setPassword(password)
        receivedRow.isHidden = false
        showStatus("", isError: false)
    }

    // MARK: - Keys

    var shortcutHints: [ShortcutHint] {
        return [ShortcutHint(revealButton, "⌘Y"),
                ShortcutHint(generateButton, "⌘G"),
                ShortcutHint(giveButton, PasswordTransferView.key),
                ShortcutHint(transferView.closeButton, PasswordTransferView.key),
                ShortcutHint(receiveButton, "⌘R"),
                ShortcutHint(cancelButton, "Esc")]
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        guard let action = FingerprintPasswordKeyAction.action(character: event.charactersIgnoringModifiers?.lowercased(),
                                                               modifiers: event.modifierFlags) else { return false }
        switch action {
        case .toggleReveal: toggleReveal()
        case .generate:     openPasswordGenerator()
        case .transfer:     toggleTransfer()
        case .receive:      openCameraScanner()
        }
        return true
    }
}

// MARK: - NSTextFieldDelegate

extension CPYCryptoPasswordManagerViewController: NSTextFieldDelegate {

    func controlTextDidChange(_ obj: Notification) {
        receivedRow.isHidden = true
        // 入力しているあいだは、途中で伏せ字に戻さない
        if isRevealed { autoMask.start() }
        passwordDidChange()
        updatePlainHeight()
        resizeWindowToFitContent()
    }
}

// MARK: - UI Setup

fileprivate extension CPYCryptoPasswordManagerViewController {

    func setupUI() {
        let titleLabel = NSTextField(labelWithString: L10n.fingerprintTitle)
        titleLabel.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        transferView.onClose = { [weak self] in
            self?.transferCard.isHidden = false
            self?.resizeWindowToFitContent()
        }
        makeReceivedRow()
        statusLabel.isHidden = true
        configure(generateButton, title: L10n.fingerprintGenerate, symbol: "key", toolTip: "⌘G", action: #selector(openPasswordGenerator))
        configure(cancelButton, title: L10n.cancel, toolTip: "Esc", action: #selector(closeSelf))
        saveButton.configure(title: L10n.cryptoRegisterUpdate, key: "⏎")
        saveButton.keyEquivalent = "\r"
        saveButton.target = self
        saveButton.action = #selector(saveAction)
        DialogLayout.fill(view, with: [
            titleLabel,
            makePasswordRow(),
            DialogLayout.labeledRow("", [generateButton, DialogLayout.spacer()]),
            transferCard,
            transferView,
            receivedRow,
            statusLabel,
            DialogLayout.footer([DialogLayout.spacer(), cancelButton, saveButton])
        ], width: Layout.width)
    }

    private func configure(_ button: NSButton, title: String, symbol: String? = nil, toolTip: String, action: Selector) {
        button.title = title
        button.bezelStyle = .rounded
        button.toolTip = toolTip
        button.target = self
        button.action = action
        button.setContentHuggingPriority(.required, for: .horizontal)
        guard let symbol = symbol else { return }
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        button.imagePosition = .imageLeading
    }

    private func makePasswordRow() -> NSView {
        for field in [maskedField, plainField] {
            field.placeholderString = L10n.cryptoKeyPlaceholder
            field.delegate = self
            field.setContentHuggingPriority(.init(1), for: .horizontal)
            field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        // 長いパスワードは折り返して、全体を確かめられるようにする
        plainField.limitToRomanInput()
        plainField.concealsCopy = true
        plainField.usesSingleLineMode = false
        plainField.maximumNumberOfLines = Layout.maxLines
        plainField.cell?.wraps = true
        plainField.cell?.isScrollable = false
        plainField.lineBreakMode = .byCharWrapping
        plainField.font = .monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        plainField.isHidden = true
        revealButton.image = NSImage(systemSymbolName: "eye", accessibilityDescription: nil)
        revealButton.isBordered = false
        revealButton.toolTip = ShortcutHint.toolTip(L10n.secureInfoRevealValue, "⌘Y")
        revealButton.setAccessibilityLabel(L10n.secureInfoRevealValue)
        revealButton.target = self
        revealButton.action = #selector(toggleReveal)
        revealButton.widthAnchor.constraint(equalToConstant: 28).isActive = true
        let row = DialogLayout.labeledRow(L10n.cryptoKey, [maskedField, plainField, revealButton])
        row.alignment = .firstBaseline
        return row
    }

    private func makeTransferCard() -> NSView {
        let title = NSTextField(labelWithString: L10n.transferCardTitle)
        title.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        configure(giveButton, title: L10n.transferGive, toolTip: PasswordTransferView.key, action: #selector(toggleTransfer))
        configure(receiveButton, title: L10n.transferReceive, toolTip: "⌘R", action: #selector(openCameraScanner))
        let stack = DialogLayout.column([title, DialogLayout.note(L10n.transferCardNote),
                                         DialogLayout.row([giveButton, receiveButton])], spacing: 4)
        stack.setCustomSpacing(10, after: stack.views[1])
        let card = FramedView()
        card.embed(stack)
        return card
    }

    private func makeReceivedRow() {
        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)
        icon.contentTintColor = .controlAccentColor
        let label = NSTextField(wrappingLabelWithString: L10n.cryptoQRScanned)
        label.isSelectable = false
        label.font = .systemFont(ofSize: 12)
        [icon, label].forEach { receivedRow.addArrangedSubview($0) }
        receivedRow.isHidden = true
    }
}
