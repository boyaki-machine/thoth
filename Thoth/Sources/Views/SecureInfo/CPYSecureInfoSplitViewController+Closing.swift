//
//  CPYSecureInfoSplitViewController+Closing.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

// MARK: - Closing
//
// ウィンドウを閉じるときと、アプリを終了するときに、保存できていないものを黙って捨てないための確認。
// 画面ロックで閉じるときは closeForSecurity()（+Observers.swift）が別に扱う。
extension CPYSecureInfoSplitViewController: NSWindowDelegate {

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard !isClosingForSecurity else { return true }
        // 添付ファイルを保存している間に閉じると、残りが黙って取りやめになる
        guard !isSavingAttachments else {
            if sender.isVisible { attachmentsBusyAlert().beginSheetModal(for: sender, completionHandler: nil) }
            return false
        }
        guard !commitBeforeClosing() else { return true }
        if sender.isVisible {
            discardAlert().beginSheetModal(for: sender) { [weak self, weak sender] response in
                guard response == .alertSecondButtonReturn else { return }
                self?.discardEdits()
                sender?.close()
            }
        }
        return false
    }

    /// アプリを終了してよいか。保存できていないものがあれば、捨ててよいかを確かめる
    /// - Parameter ask: 確認を出して、押されたボタンを返す
    func shouldTerminate(ask: (NSAlert) -> NSApplication.ModalResponse = { $0.runModal() }) -> Bool {
        guard !isSavingAttachments else {
            _ = ask(attachmentsBusyAlert())
            return false
        }
        guard !commitBeforeClosing() else { return true }
        guard ask(discardAlert()) == .alertSecondButtonReturn else { return false }
        discardEdits()
        return true
    }

    /// 打ちかけの内容を確定して保存する。失敗の知らせは、続けて出す確認に任せる
    private func commitBeforeClosing() -> Bool {
        view.window?.makeFirstResponder(nil)
        hasShownCommitFailure = true
        defer { hasShownCommitFailure = false }
        return commitIfNeeded()
    }

    private func discardEdits() {
        editor.beginEditing(itemID: nil)
    }

    private func attachmentsBusyAlert() -> NSAlert {
        let alert = NSAlert()
        alert.messageText = L10n.secureAttachments
        alert.informativeText = L10n.secureAttachmentsBusyClosing
        return alert
    }

    private func discardAlert() -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.secureInfoCloseUnsaved
        alert.informativeText = editor.commitOutcome() == .titleRequired
            ? L10n.secureInfoTitleRequired : L10n.secureInfoSaveFailed
        alert.addButton(withTitle: L10n.cancel)
        alert.addButton(withTitle: L10n.secureInfoDiscardAndClose).hasDestructiveAction = true
        return alert
    }
}
