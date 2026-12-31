//
//  CPYCryptoWindowController.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2018 Clipy Project.
//

import Cocoa

// MARK: - Window Controller

/// ファイル・フォルダの暗号化／復号ウィンドウのコントローラ。
/// アプリ起動中に一度だけ生成されるシングルトン。
final class CPYCryptoWindowController: NSWindowController {

    static let shared: CPYCryptoWindowController = {
        let viewController = CPYCryptoViewController()
        let window = NSWindow(contentViewController: viewController)
        window.title = L10n.encryptDecrypt
        window.styleMask = [.titled, .closable]
        // 別のデスクトップスペースへ移動していても、表示時は現在のスペースに出す
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.center()
        return CPYCryptoWindowController(window: window)
    }()

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        // 現在のスペースの最前面に出す
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(self)
        // 開くたびに前回の入力内容をクリアして初期状態にする
        (contentViewController as? CPYCryptoViewController)?.resetForm()
    }
}

// MARK: - View Controller

/// 暗号化／復号の画面。
///
/// 上で処理を選び、ファイルかフォルダを 1 つ受け取って、右下の 1 つのボタンで実行する。
/// 暗号化が済むと、同じ場所に完了の表示と、Thoth が無くても復号できるコマンドを出す。
///
/// 並べ方は `+Layout`、入力とキーの規則は `CryptoForm` / `CryptoKeyAction`、
/// 暗号化の中身は `CryptoService`（AES-256-CBC + PBKDF2 + HMAC。インプロセスで実行）を参照。
final class CPYCryptoViewController: NSViewController {

    private let service = CryptoService()

    // 同じクラスの拡張（+Layout）から使うため internal
    let modeControl = NSSegmentedControl()
    /// 切り替えの左右に重ねる透明な目印。キーの札を、押す側それぞれに出すために使う
    let modeAnchors = [NSView(), NSView()]
    let dropView = FileDropView()
    let outputNameField = NSTextField()
    let passwordField = NSSecureTextField()
    // Tab でフォーカスを受け取れるよう、ボタンは TabCapturingButton を使う
    let fingerprintButton = TabCapturingButton()
    let statusLabel = NSTextField(wrappingLabelWithString: "")
    let manageButton = TabCapturingButton()
    let runButton = PrimaryActionButton()
    let resultLabel = NSTextField(labelWithString: "")
    let resultNoteLabel = NSTextField(labelWithString: "")
    let revealButton = TabCapturingButton()
    /// 暗号化に成功した後に出す openssl の復号コマンド（選択・コピー可能）
    let recoveryCommandField = NSTextField(wrappingLabelWithString: "")
    let copyCommandButton = TabCapturingButton()
    let nextButton = TabCapturingButton()
    /// 入力の画面と完了の画面。どちらか一方だけを見せる
    var formSections = [NSView]()
    var resultSections = [NSView]()

    private(set) var mode = CryptoMode.encrypt
    private var isModeChosenByUser = false
    /// 選択中の入力パス
    private(set) var inputURL: URL?
    private var isInputFolder = false
    private(set) var isRunning = false
    /// 完了の画面を出しているとき、保存したファイル
    private(set) var finishedURL: URL?

    private lazy var hintController = ShortcutHintController { [weak self] in self?.shortcutHints ?? [] }
    /// `viewDidAppear` で登録し `viewWillDisappear` で解除するローカルイベントモニター
    private var keyEventMonitor: Any?

    /// ファイル選択パネルは初回生成時に別プロセス（openAndSavePanelService）との
    /// 接続確立で遅延するため、事前に生成・再利用してクリック時の表示を高速化する。
    private lazy var openPanel: NSOpenPanel = {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        return panel
    }()

    override func loadView() {
        view = NSView()
        setupUI()
        updateForm()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        view.window?.makeFirstResponder(dropView.chooseButton)
        hintController.attach(to: view.window)
        guard keyEventMonitor == nil else { return }
        keyEventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, event.window === self.view.window else { return event }
            return self.handleKey(event) ? nil : event
        }
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        hintController.detach()
        if let monitor = keyEventMonitor {
            NSEvent.removeMonitor(monitor)
            keyEventMonitor = nil
        }
        // シングルトンのウィンドウなので、閉じたあとまでパスワードを持ち越さない
        passwordField.stringValue = ""
    }

    /// Esc キーでウィンドウを閉じる
    override func cancelOperation(_ sender: Any?) {
        view.window?.performClose(sender)
    }

    /// フォームを初期状態に戻す
    func resetForm() {
        // 処理の途中で開き直しても、進み具合の表示を消さない
        guard !isRunning else { return }
        mode = .encrypt
        isModeChosenByUser = false
        inputURL = nil
        isInputFolder = false
        finishedURL = nil
        outputNameField.stringValue = ""
        passwordField.stringValue = ""
        showStatus("", isError: false)
        updateForm()
        // ファイル選択パネルを事前生成してウォームアップし、初回表示の遅延を抑える
        _ = openPanel
        // 初期フォーカスをファイル選択ボタンに置く
        view.window?.makeFirstResponder(dropView.chooseButton)
    }

    // MARK: - Display

    /// 入力に合わせて表示を作り直す
    private func updateForm() {
        let isFinished = finishedURL != nil
        modeControl.selectedSegment = mode.rawValue
        modeControl.isEnabled = !isRunning
        formSections.forEach { $0.isHidden = isFinished }
        resultSections.forEach { $0.isHidden = !isFinished }
        statusLabel.isHidden = isFinished || statusLabel.stringValue.isEmpty

        updateDropView()
        dropView.isEnabled = !isRunning
        [outputNameField, passwordField].forEach { $0.isEnabled = !isRunning }
        [fingerprintButton, manageButton].forEach { $0.isEnabled = !isRunning }
        runButton.configure(title: mode.title, key: mode.key)
        updateRunButton()
        resizeWindowToFitContent()
    }

    private func updateDropView() {
        guard let url = inputURL else {
            dropView.show(symbol: "doc", title: L10n.cryptoDropTitle, note: L10n.cryptoDropNoteEmpty)
            return
        }
        let name = url.lastPathComponent
        if isInputFolder {
            dropView.show(symbol: "folder", title: name, note: L10n.cryptoDropNoteFolder)
        } else if CryptoForm.isEncryptedFile(url, isFolder: false), mode == .decrypt {
            dropView.show(symbol: "lock", title: name, note: L10n.cryptoDropNoteEncrypted)
        } else {
            dropView.show(symbol: "doc", title: name, note: L10n.cryptoDropNote)
        }
    }

    private func updateRunButton() {
        let isFilled = inputURL != nil && !outputNameField.stringValue.isEmpty && !passwordField.stringValue.isEmpty
        runButton.isEnabled = isFilled && !isRunning
    }

    func showStatus(_ message: String, isError: Bool) {
        statusLabel.stringValue = message
        statusLabel.textColor = isError ? .systemRed : .secondaryLabelColor
        statusLabel.isHidden = message.isEmpty || finishedURL != nil
        resizeWindowToFitContent()
    }

    /// 暗号化の完了を出す
    private func showResult(url: URL, command: String) {
        finishedURL = url
        // 完了の画面では使わないので、残さない
        passwordField.stringValue = ""
        resultLabel.stringValue = L10n.cryptoDoneTitle
        resultNoteLabel.stringValue = url.lastPathComponent
        resultNoteLabel.toolTip = url.path
        recoveryCommandField.stringValue = command
        updateForm()
        view.window?.makeFirstResponder(revealButton)
    }

    // MARK: - Actions

    @objc func modeChanged() {
        guard let mode = CryptoMode(rawValue: modeControl.selectedSegment) else { return }
        select(mode)
    }

    /// 利用者の操作で処理を切り替える。完了の画面からは、新しい入力へ戻る
    func select(_ newMode: CryptoMode) {
        guard !isRunning else { return }
        if finishedURL != nil { resetForm() }
        if let url = inputURL {
            outputNameField.stringValue = CryptoForm.outputName(current: outputNameField.stringValue,
                                                                for: url, from: mode, to: newMode)
        }
        mode = newMode
        isModeChosenByUser = true
        showStatus("", isError: false)
        updateForm()
    }

    @objc func chooseInput() {
        guard !isRunning, let window = view.window, window.attachedSheet == nil else { return }
        // NSOpenPanel はフォルダをハイライトして Return を押すと中にナビゲートしてしまい、
        // 選択が確定しない。Return をローカルで捕捉し、選択があればその場で確定する。
        var keyMonitor: Any?
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, event.window === self.openPanel,
                  event.keyCode == 36 || event.keyCode == 76 else { return event } // Return / Enter
            guard let url = self.openPanel.urls.first else { return event }
            self.openPanel.cancel(nil)
            self.updateInput(url: url)
            return nil
        }
        openPanel.beginSheetModal(for: window) { [weak self] response in
            if let monitor = keyMonitor { NSEvent.removeMonitor(monitor); keyMonitor = nil }
            guard response == .OK, let url = self?.openPanel.url else { return }
            self?.updateInput(url: url)
        }
    }

    @objc func chooseNextInput() {
        resetForm()
        chooseInput()
    }

    func updateInput(url: URL) {
        guard !isRunning else { return }
        var isDirectory: ObjCBool = false
        FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
        isInputFolder = isDirectory.boolValue
        inputURL = url
        mode = CryptoForm.mode(for: url, isFolder: isInputFolder, current: mode, isChosenByUser: isModeChosenByUser)
        outputNameField.stringValue = CryptoForm.defaultOutputName(for: url, mode: mode)
        showStatus("", isError: false)
        updateForm()
        view.window?.makeFirstResponder(passwordField)
    }

    @objc func runAction() {
        guard !isRunning, finishedURL == nil else { return }
        guard let inputURL = inputURL else {
            showStatus(L10n.cryptoErrorInputNotFound, isError: true)
            return
        }
        let password = passwordField.stringValue
        guard !password.isEmpty else {
            showStatus(L10n.cryptoErrorEmptyPassword, isError: true)
            return
        }
        let outputName = outputNameField.stringValue.trimmingCharacters(in: .whitespaces)
        guard CryptoService.isValidOutputName(outputName) else {
            showStatus(L10n.cryptoErrorEmptyOutputName, isError: true)
            return
        }
        let outputURL = inputURL.deletingLastPathComponent().appendingPathComponent(outputName)

        isRunning = true
        showStatus(mode == .encrypt ? L10n.cryptoEncrypting : L10n.cryptoDecrypting, isError: false)
        updateForm()
        let command = { [isInputFolder] (url: URL) in
            CryptoService.opensslDecryptCommand(encryptedPath: url.path, outputName: inputURL.lastPathComponent,
                                                isFolder: isInputFolder)
        }
        if mode == .encrypt {
            service.encrypt(inputURL: inputURL, outputURL: outputURL, password: password) { [weak self] result in
                self?.finish(result) { self?.showResult(url: $0, command: command($0)) }
            }
        } else {
            service.decrypt(inputURL: inputURL, outputURL: outputURL, password: password) { [weak self] result in
                // 復号はウィンドウを閉じ、生成物を Finder で選択表示する
                self?.finish(result) {
                    self?.view.window?.performClose(self)
                    NSWorkspace.shared.activateFileViewerSelecting([$0])
                }
            }
        }
    }

    private func finish(_ result: Result<URL, Error>, onSuccess: (URL) -> Void) {
        isRunning = false
        switch result {
        case .success(let url):
            showStatus("", isError: false)
            updateForm()
            onSuccess(url)
        case .failure(let error):
            showStatus(error.localizedDescription, isError: true)
            updateForm()
        }
    }

    /// Touch ID 認証後、登録済みの固定パスワードをパスワード欄に入力する
    @objc func fingerprintAuthenticate() {
        guard !isRunning else { return }
        let service = AppEnvironment.current.secureMenuService
        guard service.hasCryptoPassword() else {
            showStatus(L10n.cryptoNoFingerprintPassword, isError: true)
            return
        }
        service.authenticate(reason: L10n.cryptoFingerprintReason) { [weak self] success in
            guard let self = self else { return }
            // 認証ダイアログにフォーカスが移るため、自分のウィンドウを前面に戻す
            self.activateWindow()
            guard success, let password = service.loadCryptoPassword() else {
                self.showStatus(L10n.cryptoFingerprintFailed, isError: true)
                return
            }
            self.passwordField.stringValue = password
            self.updateRunButton()
            self.showStatus(L10n.cryptoFingerprintApplied, isError: false)
        }
    }

    /// 認証ダイアログ等でフォーカスが外れた後、このウィンドウを前面に戻す。
    /// Touch ID の認証 UI が完全に閉じる前に前面化すると失敗するため、少し遅延させる。
    private func activateWindow() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            NSApp.activate(ignoringOtherApps: true)
            self?.view.window?.makeKeyAndOrderFront(nil)
        }
    }

    /// 指紋パスワード管理をシートとして表示する（呼び出し元が明確なためモーダル。
    /// シートの間はこのウィンドウは操作不能になり、閉じるとフォーカスが戻る）
    @objc func openFingerprintPasswordManager() {
        presentAsSheet(CPYCryptoPasswordManagerViewController())
    }

    @objc func revealInFinder() {
        guard let url = finishedURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    /// 復号コマンドをクリップボードにコピーする
    /// （パスワードはプレースホルダーのため秘匿情報は含まれず、通常コピーでよい）
    @objc func copyRecoveryCommand() {
        AppEnvironment.current.pasteService.copyToPasteboard(with: recoveryCommandField.stringValue)
        copyCommandButton.title = L10n.copied
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.copyCommandButton.title = L10n.cryptoCopyCommand
        }
    }
}

// MARK: - Keys

extension CPYCryptoViewController {

    var shortcutHints: [ShortcutHint] {
        return [ShortcutHint(modeAnchors[0], CryptoMode.encrypt.key),
                ShortcutHint(modeAnchors[1], CryptoMode.decrypt.key),
                ShortcutHint(dropView.chooseButton, "⌘F"),
                ShortcutHint(fingerprintButton, "⌘T"),
                ShortcutHint(nextButton, "⌘F")]
    }

    /// Tab で移る順序。使えない・見えていないものは飛ばす
    private var focusOrder: [NSView] {
        let views: [NSControl] = [dropView.chooseButton, outputNameField, passwordField, fingerprintButton,
                                  manageButton, runButton, revealButton, copyCommandButton, nextButton]
        return views.filter { $0.isEnabled && !$0.isHiddenOrHasHiddenAncestor }
    }

    /// - Returns: キーをここで使い切ったか
    fileprivate func handleKey(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if event.keyCode == 48, flags.isEmpty || flags == .shift { // Tab / Shift+Tab
            moveFocus(backward: flags == .shift)
            return true
        }
        // Return / Enter: ボタンにフォーカスがあればそのボタンを押下する
        if event.keyCode == 36 || event.keyCode == 76, flags.isEmpty,
           let focusedButton = view.window?.firstResponder as? NSButton {
            focusedButton.performClick(nil)
            return true
        }
        guard let action = CryptoKeyAction.action(character: event.charactersIgnoringModifiers?.lowercased(),
                                                  modifiers: flags, mode: mode,
                                                  isFinished: finishedURL != nil) else { return false }
        switch action {
        case .chooseFile:
            if finishedURL != nil { resetForm() }
            chooseInput()
        case .touchID:              fingerprintAuthenticate()
        case .switchMode(let mode): select(mode)
        case .run:                  runAction()
        }
        return true
    }

    /// Tab / Shift+Tab でフォーカスを次（前）の要素へ循環させる
    private func moveFocus(backward: Bool) {
        let order = focusOrder
        guard let window = view.window, !order.isEmpty else { return }
        // テキストフィールド編集中は field editor が firstResponder になるため currentEditor でも判定する
        let current = order.firstIndex { $0 === window.firstResponder || ($0 as? NSTextField)?.currentEditor() != nil }
        let next = current.map { ($0 + (backward ? order.count - 1 : 1)) % order.count } ?? 0
        window.makeFirstResponder(order[next])
    }
}

// MARK: - NSTextFieldDelegate

extension CPYCryptoViewController: NSTextFieldDelegate {

    func controlTextDidChange(_ obj: Notification) {
        updateRunButton()
    }
}
