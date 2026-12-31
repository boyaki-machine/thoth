//
//  RecoveryKeyPrompt.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// 新しく作った回復キーを見せるシート。
///
/// ここで閉じると二度と表示できないので、次のシート（`RecoveryKeyEntryPrompt`）で
/// 保存先から取り出して入力してもらい、控えられたことを確かめる
final class RecoveryKeyDisplayPrompt: NSObject {

    private static let width: CGFloat = 300
    /// コピーした回復キーをクリップボードに残す時間。別のアプリを開いて保存するまでの分
    static let clipboardLifetime: TimeInterval = 120

    let recoveryKey: RecoveryKey
    let alert = NSAlert()
    let keyLabel: NSTextField
    let copyButton = NSButton()

    init(recoveryKey: RecoveryKey) {
        self.recoveryKey = recoveryKey
        keyLabel = NSTextField(wrappingLabelWithString: recoveryKey.text)
        super.init()
        alert.messageText = L10n.vaultRecoveryKey
        alert.informativeText = L10n.vaultRecoveryKeyShow
        alert.addButton(withTitle: L10n.vaultContinue)
        alert.addButton(withTitle: L10n.cancel)
        keyLabel.font = .monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
        keyLabel.setAccessibilityLabel(L10n.vaultRecoveryKey)
        keyLabel.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
        copyButton.title = L10n.copyPassword
        copyButton.bezelStyle = .rounded
        copyButton.target = self
        copyButton.action = #selector(copyKey)
        alert.accessoryView = RecoveryKeyPromptLayout.stack([keyLabel, copyButton])
        // 画面共有や収録に回復キーを写さない
        alert.window.sharingType = .none
    }

    func present(for window: NSWindow, onContinue: @escaping (RecoveryKey) -> Void) {
        alert.beginSheetModal(for: window) { response in
            self.keyLabel.stringValue = ""
            guard response == .alertFirstButtonReturn else { return }
            onContinue(self.recoveryKey)
        }
    }

    @objc private func copyKey() {
        let pasteService = AppEnvironment.current.pasteService
        pasteService.copyConcealedToPasteboard(with: recoveryKey.text)
        pasteService.scheduleConcealedClear(after: Self.clipboardLifetime)
    }
}

/// 回復キーを入力してもらうシート
final class RecoveryKeyEntryPrompt: NSObject, NSTextFieldDelegate {

    enum Purpose {
        /// オンにする前に、控えたものを確かめる
        case confirm
        /// 控えてあるものが今も使えるかを確かめる
        case check
        /// この Mac の鍵が使えないときに開く
        case recover
    }

    /// 回復キーが 1 行に収まる幅
    private static let width: CGFloat = 330

    let alert = NSAlert()
    let field = NSTextField()
    let problemLabel = NSTextField(wrappingLabelWithString: " ")

    /// - Parameter failedBefore: 直前に入力された回復キーが違っていた場合 true（その旨を表示する）
    init(purpose: Purpose, failedBefore: Bool = false) {
        super.init()
        alert.messageText = L10n.vaultRecoveryKey
        switch purpose {
        case .confirm: alert.informativeText = L10n.vaultRecoveryKeyConfirm
        case .check:   alert.informativeText = L10n.vaultRecoveryKeyCheck
        case .recover: alert.informativeText = L10n.vaultRecoveryKeyRecover
        }
        alert.addButton(withTitle: L10n.vaultContinue)
        alert.addButton(withTitle: L10n.cancel)
        field.placeholderString = Self.placeholder
        field.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        field.setAccessibilityLabel(L10n.vaultRecoveryKey)
        field.usesSingleLineMode = true
        field.delegate = self
        field.limitToRomanInput()
        problemLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        problemLabel.textColor = .secondaryLabelColor
        NSLayoutConstraint.activate([
            field.widthAnchor.constraint(equalToConstant: Self.width),
            problemLabel.widthAnchor.constraint(equalToConstant: Self.width),
            // 入力の途中で文言が 2 行になっても、シートの高さを変えない
            problemLabel.heightAnchor.constraint(equalToConstant: 42)
        ])
        alert.accessoryView = RecoveryKeyPromptLayout.stack([field, problemLabel])
        alert.window.initialFirstResponder = field
        alert.window.sharingType = .none
        update()
        if failedBefore { problemLabel.stringValue = L10n.vaultRecoveryKeyMismatch }
    }

    private static let placeholder = Array(repeating: "XXXX", count: 9).joined(separator: "-")

    func present(for window: NSWindow, onSubmit: @escaping (RecoveryKey) -> Void) {
        alert.beginSheetModal(for: window) { response in
            let key = try? RecoveryKey(parsing: self.field.stringValue)
            self.field.stringValue = ""
            guard response == .alertFirstButtonReturn, let key = key else { return }
            onSubmit(key)
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        update()
    }

    /// 文字数がそろうまでは何も言わず、そろったのに読み取れないときだけ打ち間違いを知らせる
    private func update() {
        do {
            _ = try RecoveryKey(parsing: field.stringValue)
            problemLabel.stringValue = " "
            alert.buttons.first?.isEnabled = true
        } catch {
            problemLabel.stringValue = (error as? RecoveryKey.ParseError) == .mistyped ? L10n.vaultRecoveryKeyMistyped : " "
            alert.buttons.first?.isEnabled = false
        }
    }
}

private enum RecoveryKeyPromptLayout {
    static func stack(_ views: [NSView]) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 0, bottom: 0, right: 0)
        stack.frame = NSRect(origin: .zero, size: stack.fittingSize)
        return stack
    }
}
