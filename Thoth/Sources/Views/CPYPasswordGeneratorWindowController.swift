//
//  CPYPasswordGeneratorWindowController.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2018 Clipy Project.
//

import Cocoa

// MARK: - Window Controller

/// パスワード生成ウィンドウのコントローラ。
/// アプリ起動中に一度だけ生成されるシングルトン。表示のたびに新しいパスワードを生成する。
final class CPYPasswordGeneratorWindowController: NSWindowController {

    static let shared: CPYPasswordGeneratorWindowController = {
        let viewController = CPYPasswordGeneratorViewController()
        let window = NSWindow(contentViewController: viewController)
        window.title = L10n.passwordGenerator
        window.styleMask = [.titled, .closable]
        window.center()
        return CPYPasswordGeneratorWindowController(window: window)
    }()

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        window?.makeKeyAndOrderFront(self)
        // 新規パスワードの生成は VC の viewDidAppear で行われる
        // （シート表示と独立ウィンドウ表示の両方で同じ挙動にするため）
    }
}

// MARK: - Key Action

/// パスワード生成のキー操作の判定（純粋関数）
enum PasswordGeneratorKeyAction: Equatable {
    case copy
    case transfer

    static func action(character: String?, modifiers: NSEvent.ModifierFlags) -> PasswordGeneratorKeyAction? {
        guard modifiers.intersection([.command, .shift, .option, .control]) == .command else { return nil }
        switch character {
        case "c": return .copy
        case "k": return .transfer
        default:  return nil
        }
    }
}

// MARK: - View Controller

/// パスワード生成の画面。独立したウィンドウと、指紋パスワード管理・セキュア情報のシートの両方で使う。
///
/// 上に生成したパスワードと小さな「作り直す」、その下に条件を置く。
/// QR コードは「ほかの Mac に渡す…」を押したときだけ出す。
final class CPYPasswordGeneratorViewController: NSViewController {

    private enum Layout {
        static let width: CGFloat = 440
        static let labelWidth: CGFloat = 72
    }

    private static let defaultLength = 16

    private let service = PasswordGenerateService()

    // 選択してコピーすると秘匿マーカーが付かず履歴に残るため、選べない表示にする
    let passwordField = NSTextField(labelWithString: "")
    let transferView = PasswordTransferView()
    private let titleLabel = NSTextField(labelWithString: L10n.passwordGenerator)
    private let lengthField = NSTextField()
    private let lengthSlider = NSSlider()
    private lazy var lettersCheckbox = NSButton(checkboxWithTitle: L10n.passwordLetters, target: self, action: #selector(lettersCheckboxChanged))
    private lazy var digitsCheckbox = NSButton(checkboxWithTitle: L10n.passwordDigits, target: nil, action: nil)
    private lazy var symbolsCheckbox = NSButton(checkboxWithTitle: L10n.passwordSymbols, target: nil, action: nil)
    private lazy var caseCheckbox = NSButton(checkboxWithTitle: L10n.passwordDistinguishCase, target: nil, action: nil)
    private lazy var easyToTypeCheckbox = NSButton(checkboxWithTitle: L10n.easyToTypePassword, target: nil, action: nil)
    private let regenerateButton = NSButton()
    let transferButton = NSButton()
    let copyButton = PrimaryActionButton()
    private let closeButton = NSButton()

    private lazy var hintController = ShortcutHintController { [weak self] in self?.shortcutHints ?? [] }
    private var keyEventMonitor: Any?
    /// ビューコントローラを持たないウィンドウ（NSAlert）のシートとして出したときの閉じ方
    private(set) var closeSheet: (() -> Void)?

    /// 指定したウィンドウのシートとして出す。NSAlert には `presentAsSheet` を使えないため
    func beginSheet(on parent: NSWindow) {
        let sheet = NSWindow(contentViewController: self)
        sheet.styleMask = [.titled]
        closeSheet = { [weak parent, weak sheet] in
            guard let sheet = sheet else { return }
            parent?.endSheet(sheet)
        }
        parent.beginSheet(sheet) { [weak self] _ in
            sheet.orderOut(nil)
            self?.closeSheet = nil
        }
    }

    override func loadView() {
        view = NSView()
        setupUI()
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        // パスワードを平文で出すので、画面共有・収録には載せない
        view.window?.sharingType = .none
        // シートには閉じるボタンも題名もないので、画面の中に置く
        let isSheet = presentingViewController != nil || closeSheet != nil
        [titleLabel, closeButton].forEach { $0.isHidden = !isSheet }
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        resizeWindowToFitContent()
        hintController.attach(to: view.window)
        if keyEventMonitor == nil {
            keyEventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self = self, event.window === self.view.window else { return event }
                return self.handleKey(event) ? nil : event
            }
        }
        // 表示のたびに条件に基づいた新しいパスワードを生成する
        generateAction()
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        hintController.detach()
        if let monitor = keyEventMonitor { NSEvent.removeMonitor(monitor) }
        keyEventMonitor = nil
        transferView.close()
        // シングルトンのウィンドウなので、閉じたあとまでパスワードを持ち越さない
        passwordField.stringValue = ""
    }

    /// Esc キーで閉じる
    override func cancelOperation(_ sender: Any?) {
        closeSelf()
    }

    /// シート（presentAsSheet）の場合は dismiss、独立ウィンドウの場合は close する
    @objc private func closeSelf() {
        if let closeSheet = closeSheet {
            closeSheet()
        } else if presentingViewController != nil {
            presentingViewController?.dismiss(self)
        } else {
            view.window?.performClose(self)
        }
    }

    // MARK: - Keys

    var shortcutHints: [ShortcutHint] {
        return [ShortcutHint(regenerateButton, "⏎"),
                ShortcutHint(transferButton, PasswordTransferView.key),
                ShortcutHint(transferView.closeButton, PasswordTransferView.key),
                ShortcutHint(closeButton, "Esc")]
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        guard let action = PasswordGeneratorKeyAction.action(character: event.charactersIgnoringModifiers?.lowercased(),
                                                             modifiers: event.modifierFlags) else { return false }
        switch action {
        case .copy:     copyAction()
        case .transfer: toggleTransfer()
        }
        return true
    }

    // MARK: - Actions

    /// 指定条件に基づいて新規パスワードを生成して表示する
    @objc func generateAction() {
        let conditions = currentConditions()
        guard conditions.hasAnyCharacterType else {
            NSSound.beep()
            return
        }
        regenerateButton.isEnabled = false
        service.generate(conditions: conditions) { [weak self] password in
            guard let self = self else { return }
            self.regenerateButton.isEnabled = true
            guard let password = password else {
                NSSound.beep()
                return
            }
            self.passwordField.stringValue = password
            // 出している QR コードと、表示中のパスワードを食い違わせない
            if self.transferView.isShowingCode, !self.transferView.show(password) { self.transferView.close() }
        }
    }

    /// 「ほかの Mac に渡す」の QR コードを出し入れする
    @objc func toggleTransfer() {
        guard !transferView.isShowingCode else { return transferView.close() }
        guard transferView.show(passwordField.stringValue) else {
            NSSound.beep()
            return
        }
        transferButton.isHidden = true
        resizeWindowToFitContent()
    }

    /// 現在表示中のパスワードをクリップボードにコピーする。
    /// 生成物はパスワードなので秘匿マーカー付きでコピーし（履歴に残さない）、
    /// 一定時間後に自動クリアする
    @objc private func copyAction() {
        let password = passwordField.stringValue
        guard !password.isEmpty else {
            NSSound.beep()
            return
        }
        AppEnvironment.current.pasteService.copyConcealedToPasteboard(with: password)
        AppEnvironment.current.pasteService.scheduleConcealedClear()
        copyButton.configure(title: L10n.copied, key: "")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.copyButton.configure(title: L10n.copyPassword, key: "⌘C")
        }
    }

    @objc private func lettersCheckboxChanged() {
        // 大文字小文字の区別は英字が有効なときのみ意味を持つ
        caseCheckbox.isEnabled = lettersCheckbox.state == .on
    }

    @objc private func lengthSliderChanged() {
        lengthField.integerValue = lengthSlider.integerValue
    }

    @objc private func lengthFieldChanged() {
        let clamped = min(max(lengthField.integerValue, PasswordGenerateService.minimumLength),
                          PasswordGenerateService.maximumLength)
        lengthField.integerValue = clamped
        lengthSlider.integerValue = clamped
    }

    private func currentConditions() -> PasswordGenerateService.Conditions {
        lengthFieldChanged()
        return PasswordGenerateService.Conditions(length: lengthField.integerValue,
                                                  useLetters: lettersCheckbox.state == .on,
                                                  useDigits: digitsCheckbox.state == .on,
                                                  useSymbols: symbolsCheckbox.state == .on,
                                                  distinguishCase: caseCheckbox.state == .on,
                                                  easyToType: easyToTypeCheckbox.state == .on)
    }
}

// MARK: - UI Setup

fileprivate extension CPYPasswordGeneratorViewController {

    func setupUI() {
        titleLabel.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        titleLabel.isHidden = true
        transferView.onClose = { [weak self] in
            self?.transferButton.isHidden = false
            self?.resizeWindowToFitContent()
        }
        lettersCheckbox.state = .on
        digitsCheckbox.state = .on
        symbolsCheckbox.state = .off
        caseCheckbox.state = .on
        easyToTypeCheckbox.state = .off

        let types = DialogLayout.row([lettersCheckbox, digitsCheckbox, symbolsCheckbox], spacing: 18)
        let options = DialogLayout.column([types, caseCheckbox, easyToTypeCheckbox], spacing: 8)
        let typesRow = DialogLayout.labeledRow(L10n.characterTypes, [options], labelWidth: Layout.labelWidth)
        typesRow.alignment = .firstBaseline
        DialogLayout.fill(view, with: [titleLabel, makePasswordCard(), makeLengthRow(), typesRow, transferView, makeFooter()],
                          width: Layout.width)
    }

    private func makePasswordCard() -> NSView {
        passwordField.font = NSFont(name: "Menlo", size: 20) ?? .systemFont(ofSize: 20)
        passwordField.alignment = .center
        passwordField.isSelectable = false
        passwordField.lineBreakMode = .byTruncatingMiddle
        passwordField.setContentHuggingPriority(.init(1), for: .horizontal)
        passwordField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        regenerateButton.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: L10n.passwordRegenerate)
        regenerateButton.isBordered = false
        regenerateButton.contentTintColor = .controlAccentColor
        regenerateButton.toolTip = ShortcutHint.toolTip(L10n.passwordRegenerate, "⏎")
        regenerateButton.keyEquivalent = "\r"
        regenerateButton.target = self
        regenerateButton.action = #selector(generateAction)
        NSLayoutConstraint.activate([
            regenerateButton.widthAnchor.constraint(equalToConstant: 28),
            regenerateButton.heightAnchor.constraint(equalToConstant: 28)
        ])
        let card = FramedView(insets: NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 8))
        card.embed(DialogLayout.row([passwordField, regenerateButton], spacing: 4))
        return card
    }

    private func makeLengthRow() -> NSView {
        lengthField.integerValue = Self.defaultLength
        lengthField.alignment = .right
        lengthField.limitToRomanInput()
        lengthField.target = self
        lengthField.action = #selector(lengthFieldChanged)
        lengthField.widthAnchor.constraint(equalToConstant: 52).isActive = true
        // 最小〜最大文字数までシームレスに変更できるスライダー
        lengthSlider.minValue = Double(PasswordGenerateService.minimumLength)
        lengthSlider.maxValue = Double(PasswordGenerateService.maximumLength)
        lengthSlider.integerValue = Self.defaultLength
        lengthSlider.allowsTickMarkValuesOnly = false
        lengthSlider.isContinuous = true
        lengthSlider.target = self
        lengthSlider.action = #selector(lengthSliderChanged)
        return DialogLayout.labeledRow(L10n.passwordLength, [lengthSlider, lengthField], labelWidth: Layout.labelWidth)
    }

    private func makeFooter() -> NSView {
        transferButton.title = L10n.transferGive
        transferButton.image = NSImage(systemSymbolName: "qrcode", accessibilityDescription: nil)
        transferButton.imagePosition = .imageLeading
        transferButton.toolTip = PasswordTransferView.key
        transferButton.action = #selector(toggleTransfer)
        closeButton.title = L10n.close
        closeButton.isHidden = true
        closeButton.action = #selector(closeSelf)
        copyButton.configure(title: L10n.copyPassword, key: "⌘C")
        copyButton.action = #selector(copyAction)
        [transferButton, closeButton].forEach { $0.bezelStyle = .rounded }
        [transferButton, closeButton, copyButton].forEach { $0.target = self }
        return DialogLayout.footer([transferButton, DialogLayout.spacer(), closeButton, copyButton])
    }
}
