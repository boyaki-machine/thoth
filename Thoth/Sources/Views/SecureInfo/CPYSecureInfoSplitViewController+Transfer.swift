//
//  CPYSecureInfoSplitViewController+Transfer.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa
import UniformTypeIdentifiers

// MARK: - Import / Export
//
// ファイルへの書き出しと取り込み。中身の処理は `SecureItemsTransfer`（UI 非依存）に
// 集約してあり、ここはパネルの提示と確認・取り消しの段取りだけを行う。
//
// **読み出せない状態（isKeychainAccessDenied）ではどちらも実行しない。**
// 取り込みは saveAllItems に拒否されるだけだが、書き出しは 0 件の JSON を
// 作ってしまい、ユーザーが既存のバックアップを空で上書きする事故につながる。
extension CPYSecureInfoSplitViewController {

    /// 上部のボタンを、それぞれの処理につなぐ
    func connectToolbar() {
        toolbar.onAddItem = { [weak self] in self?.addItem() }
        toolbar.onUndo = { [weak self] in self?.performUndo() }
        toolbar.onRedo = { [weak self] in self?.performRedo() }
        toolbar.onImport = { [weak self] in self?.presentImport() }
        toolbar.onExport = { [weak self] in self?.presentExport() }
        toolbar.onSettings = { [weak self] in self?.presentSettings() }
    }

    func updateToolbar() {
        toolbar.update(undo: undoStack.undoAction, redo: undoStack.redoAction, isReadOnly: editor.isReadOnly)
    }

    /// 入出力を受け付けられる状態か
    var allowsTransfer: Bool { !editor.isReadOnly }

    // MARK: - Export

    /// 書き出し。このウィンドウは認証を通して開いているので、改めて本人確認はしない
    func presentExport() {
        guard allowsTransfer, view.window != nil else { NSSound.beep(); return }
        exportFlow.present()
    }

    func makeExportFlow() -> SecureExportFlow {
        return SecureExportFlow(window: { [weak self] in self?.view.window }, authenticates: false, prepare: { [weak self] in
            self?.view.window?.makeFirstResponder(nil)
            return self?.commitIfNeeded() ?? false
        })
    }

    // MARK: - Import

    /// 取り込み。同じ ID のアイテムは上書き、それ以外は末尾に追加される
    func presentImport() {
        guard allowsTransfer, let window = view.window else { NSSound.beep(); return }
        // 打ちかけの内容を確定させてから読み込む（取り込みで上書きされて消えないように）
        view.window?.makeFirstResponder(nil)
        guard commitIfNeeded() else { return }

        let panel = NSOpenPanel()
        // 平文の JSON は、v1.6.6 以前に書き出したファイルを取り込むために受け付ける
        panel.allowedContentTypes = [SecureExportFlow.contentType, .json, OnePasswordImportFlow.contentType]
        panel.allowsMultipleSelection = false
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            self?.openImportFile(at: url)
        }
    }

    private func openImportFile(at url: URL) {
        do {
            // 1Password のファイルは添付ファイルを含んで大きいことがあるので、必要な部分だけを読む
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            if OnePasswordImporter.isExportFile(data) {
                onePasswordImportFlow.present(data)
            } else if SecureItemsTransfer.requiresPassword(data) {
                askImportPassword(for: data, failedBefore: false)
            } else {
                importItems(from: data)
            }
        } catch {
            showTransferError(error)
        }
    }

    /// 暗号化されたファイルのパスワードを尋ねて開く。間違えたら、ファイルを選び直さずに入力し直せる
    private func askImportPassword(for data: Data, failedBefore: Bool) {
        guard let window = openWindow else { return }
        let prompt = SecureTransferPasswordPrompt(purpose: .import(failedBefore: failedBefore))
        prompt.present(for: window) { [weak self] password in
            SecureExportFlow.runInBackground({ try SecureItemsTransfer.open(data, password: password) }, completion: { result in
                switch result {
                case .success(let plain): self?.importDecryptedItems(from: plain)
                case .failure:            self?.askImportPassword(for: data, failedBefore: true)
                }
            })
        }
    }

    func makeOnePasswordImportFlow() -> OnePasswordImportFlow {
        return OnePasswordImportFlow(window: { [weak self] in self?.openWindow }, apply: { [weak self] items in
            guard let self = self, let window = self.openWindow, self.allowsTransfer else { return false }
            window.makeFirstResponder(nil)
            guard self.commitIfNeeded() else { return false }
            return self.applyOnePasswordImport(items)
        })
    }

    /// 1Password から読み替えたアイテムを保存する。**書いた結果を読み直して確かめる**
    func applyOnePasswordImport(_ items: [SecureMenuItem]) -> Bool {
        pushUndoSnapshot(action: .importItems)
        let service = AppEnvironment.current.secureMenuService
        let saved: Bool = performLocalChange {
            SecureItemsTransfer.apply(items: items, cryptoPassword: nil, using: service)
        }
        reloadItems(clearsUndoHistory: false)
        return saved && SecureItemsTransfer.contains(items, in: editor.items)
    }

    /// 復号を裏で行う間はシートが閉じていて、ウィンドウを操作できる。
    /// その間に閉じられていたら取り込まず、打ちかけの内容があれば先に確定させる
    private func importDecryptedItems(from data: Data) {
        guard let window = openWindow, allowsTransfer else { return }
        window.makeFirstResponder(nil)
        guard commitIfNeeded() else { return }
        importItems(from: data)
    }

    private func importItems(from data: Data) {
        do {
            let parsed = try SecureItemsTransfer.parseImport(data)
            let service = AppEnvironment.current.secureMenuService
            // 指紋パスワードの上書きは、以前そのパスワードで暗号化したファイルを
            // 開けなくすることがあるため、登録済みで内容が異なる場合だけ確認する
            let replacesPassword = SecureItemsTransfer.replacesCryptoPassword(
                current: service.loadCryptoPassword(), incoming: parsed.cryptoPassword)
            guard replacesPassword, let window = view.window else {
                applyImport(parsed.items, cryptoPassword: parsed.cryptoPassword)
                return
            }
            NSAlert.showConfirmation(message: L10n.importSecureItems,
                                     informative: L10n.secureItemsImportOverwritesCryptoPassword,
                                     confirmTitle: L10n.importSecureItems, cancelTitle: L10n.cancel,
                                     for: window) { [weak self] in
                self?.applyImport(parsed.items, cryptoPassword: parsed.cryptoPassword)
            }
        } catch {
            showTransferError(error)
        }
    }

    /// 取り込みを反映する。
    ///
    /// **取り消しが必ず効く状態にする。** 既存のアイテムをまとめて上書きしうる操作で、
    /// この機能のなかで最も取り返しがつかない。読み直しは取り消しの世代を捨ててしまうため、
    /// ここだけは `clearsUndoHistory: false` で読み直す
    private func applyImport(_ items: [SecureMenuItem], cryptoPassword: String?) {
        pushUndoSnapshot(action: .importItems)
        let service = AppEnvironment.current.secureMenuService
        let saved: Bool = performLocalChange {
            SecureItemsTransfer.apply(items: items, cryptoPassword: cryptoPassword, using: service)
        }
        reloadItems(clearsUndoHistory: false)
        NSAlert.showNotice(message: L10n.importSecureItems,
                           informative: L10n.importedSecureItemsFormat(saved ? items.count : 0),
                           style: .informational, for: view.window)
    }

    // MARK: - Helpers

    /// 閉じられていないウィンドウ。閉じた後にシートを出すと、認証なしで画面が戻るおそれがある
    var openWindow: NSWindow? {
        guard let window = view.window, window.isVisible || window.isMiniaturized else { return nil }
        return window
    }

    private func showTransferError(_ error: Error) {
        NSAlert.showNotice(message: L10n.secureInfo,
                           informative: error.localizedDescription,
                           for: openWindow)
    }
}
