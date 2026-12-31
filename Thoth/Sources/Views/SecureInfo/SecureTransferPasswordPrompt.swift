//
//  SecureTransferPasswordPrompt.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// セキュア情報の Export / Import で、暗号化ファイルのパスワードを尋ねるシート。
///
/// 書き出しでは確認のため 2 回入力してもらい、使えない間は実行ボタンを押せなくして理由を示す。
/// 打ち間違えたパスワードで書き出すと、誰にも開けないバックアップになるため。
final class SecureTransferPasswordPrompt: NSObject, NSTextFieldDelegate {

    enum Purpose: Equatable {
        case export
        /// - Parameter failedBefore: 直前の入力で開けなかった場合 true（その旨を表示する）
        case `import`(failedBefore: Bool)
        /// 添付ファイルのパスワードを変える。自動で作ることも選べる
        /// - Parameter count: 暗号化し直すファイルの数
        case attachments(count: Int)

        /// 新しく決めるパスワードか（確認のため 2 回入力してもらう）
        var setsNewPassword: Bool {
            switch self {
            case .export, .attachments: return true
            case .import: return false
            }
        }
    }

    private static let fieldWidth: CGFloat = 280

    let purpose: Purpose
    let alert = NSAlert()
    let passwordField = NSSecureTextField()
    let confirmationField = NSSecureTextField()
    let problemLabel = NSTextField(wrappingLabelWithString: "")
    /// 書き出しのパスワードを、パスワード生成の画面で作る
    let generateButton = NSButton()
    let automaticButton = NSButton(radioButtonWithTitle: L10n.secureAttachmentPasswordAutomatic, target: nil, action: nil)
    let manualButton = NSButton(radioButtonWithTitle: L10n.secureAttachmentPasswordManual, target: nil, action: nil)

    init(purpose: Purpose) {
        self.purpose = purpose
        super.init()
        configureAlert()
        updateState()
    }

    /// シートとして表示する。実行ボタンで閉じたときだけ、入力されたパスワードを渡す
    func present(for window: NSWindow, onSubmit: @escaping (String) -> Void) {
        // completion が self を持つので、シートが閉じるまでこのオブジェクトは残る
        alert.beginSheetModal(for: window) { response in
            let password = self.chosenPassword
            // 入力欄に残さない（シートの後始末が遅れても平文を持ち続けないように）
            self.passwordField.stringValue = ""
            self.confirmationField.stringValue = ""
            guard response == .alertFirstButtonReturn, !password.isEmpty else { return }
            onSubmit(password)
        }
    }

    // MARK: - State

    /// Thoth に作らせるか
    var isAutomatic: Bool {
        guard case .attachments = purpose else { return false }
        return automaticButton.state == .on
    }

    var chosenPassword: String {
        return isAutomatic ? SecureMenuService.makeAttachmentPassword() : passwordField.stringValue
    }

    /// 生成した値は入力欄へ自動では入れない。控えを取らないまま書き出すと、開けないバックアップになるため
    @objc private func generateTapped() {
        CPYPasswordGeneratorViewController().beginSheet(on: alert.window)
    }

    @objc private func choiceChanged() {
        updateState()
        if !isAutomatic { alert.window.makeFirstResponder(passwordField) }
    }

    /// 入力の問題点の文言（純粋関数）。問題が無ければ nil
    static func problemMessage(for purpose: Purpose, password: String, confirmation: String) -> String? {
        guard purpose.setsNewPassword else { return nil }
        if case .attachments = purpose {
            let minimum = SecureMenuService.minimumAttachmentPasswordLength
            guard password.count >= minimum else { return L10n.secureItemsPasswordTooShortFormat(minimum) }
            guard SecureMenuService.containsAllKinds(password) else { return L10n.secureAttachmentPasswordKinds }
        }
        switch SecureItemsTransfer.passwordProblem(password, confirmation: confirmation) {
        case .tooShort: return L10n.secureItemsPasswordTooShortFormat(SecureItemsTransfer.minimumPasswordLength)
        case .mismatch: return L10n.secureItemsPasswordMismatch
        case nil:       return nil
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        updateState()
    }

    private func updateState() {
        passwordField.isEnabled = !isAutomatic
        confirmationField.isEnabled = !isAutomatic
        guard !isAutomatic else {
            problemLabel.stringValue = " "
            alert.buttons.first?.isEnabled = true
            return
        }
        let problem = Self.problemMessage(for: purpose, password: passwordField.stringValue,
                                          confirmation: confirmationField.stringValue)
        // 問題が無くても空白を入れて行を残し、入力の途中でシートの高さが変わらないようにする
        problemLabel.stringValue = problem ?? " "
        alert.buttons.first?.isEnabled = problem == nil && !passwordField.stringValue.isEmpty
    }

    // MARK: - Layout

    private func configureAlert() {
        let title: String
        switch purpose {
        case .export:
            title = L10n.exportSecureItems
            alert.informativeText = L10n.secureItemsExportWarning
        case .import(let failedBefore):
            title = L10n.importSecureItems
            alert.informativeText = failedBefore ? L10n.secureItemsImportPasswordFailed : L10n.secureItemsImportPassword
        case .attachments:
            title = L10n.secureAttachmentPasswordChange
            alert.informativeText = L10n.secureAttachmentPasswordChangeNote
        }
        alert.messageText = title
        alert.addButton(withTitle: title)
        alert.addButton(withTitle: L10n.cancel)

        var views: [NSView] = [passwordField]
        configure(passwordField, label: L10n.secureItemsPassword)
        if purpose.setsNewPassword {
            configure(confirmationField, label: L10n.secureItemsPasswordConfirm)
            passwordField.nextKeyView = confirmationField
            problemLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            problemLabel.textColor = .secondaryLabelColor
            problemLabel.widthAnchor.constraint(equalToConstant: Self.fieldWidth).isActive = true
            views += [confirmationField, problemLabel]
        }
        if purpose == .export {
            generateButton.title = "\(L10n.passwordGenerator)..."
            generateButton.image = NSImage(systemSymbolName: "key", accessibilityDescription: nil)
            generateButton.imagePosition = .imageLeading
            generateButton.bezelStyle = .rounded
            generateButton.toolTip = "⌘G"
            generateButton.keyEquivalent = "g"
            generateButton.keyEquivalentModifierMask = .command
            generateButton.target = self
            generateButton.action = #selector(generateTapped)
            views.append(generateButton)
        }

        if case .attachments(let count) = purpose {
            if count > 0 { alert.informativeText += "\n\n" + L10n.secureAttachmentPasswordReencryptFormat(count) }
            automaticButton.state = .on
            for button in [automaticButton, manualButton] {
                button.target = self
                button.action = #selector(choiceChanged)
            }
            views = [automaticButton, manualButton] + views
        }

        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.frame = NSRect(origin: .zero, size: stack.fittingSize)
        alert.accessoryView = stack
        if !isAutomatic { alert.window.initialFirstResponder = passwordField }
    }

    private func configure(_ field: NSSecureTextField, label: String) {
        field.placeholderString = label
        field.setAccessibilityLabel(label)
        field.delegate = self
        field.widthAnchor.constraint(equalToConstant: Self.fieldWidth).isActive = true
    }
}
