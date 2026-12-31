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

    /// ⋯ メニューの入出力と保護の設定を、それぞれの処理につなぐ
    func connectTransferActions() {
        listViewController.onImportRequested = { [weak self] in self?.presentImport() }
        listViewController.onExportRequested = { [weak self] in self?.presentExport() }
        listViewController.onVaultRequested = { [weak self] in self?.presentVault() }
        listViewController.allowsVault = { [weak self] in self?.allowsVault ?? false }
    }

    /// 入出力を受け付けられる状態か
    var allowsTransfer: Bool { !editor.isReadOnly }

    // MARK: - Export

    /// 書き出し。暗号化のパスワードを決めてもらってから保存先を選ばせる
    /// - Parameter completion: 書き出せたときに、完了の知らせの代わりに呼ぶ（続きの操作がある場合）
    func presentExport(completion: (() -> Void)? = nil) {
        guard allowsTransfer, let window = view.window else { NSSound.beep(); return }
        SecureTransferPasswordPrompt(purpose: .export).present(for: window) { [weak self] password in
            self?.showExportPanel(password: password, completion: completion)
        }
    }

    private func showExportPanel(password: String, completion: (() -> Void)?) {
        guard let window = view.window else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [Self.encryptedContentType]
        panel.nameFieldStringValue = SecureItemsTransfer.defaultFileName
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            self?.exportItems(to: url, password: password, completion: completion)
        }
    }

    private func exportItems(to url: URL, password: String, completion: (() -> Void)?) {
        // 打ちかけの内容も書き出しに含める
        view.window?.makeFirstResponder(nil)
        guard commitIfNeeded() else { return }
        // 入口の allowsTransfer が見ているのは直近の読み込み結果を写した控え。
        // パネルを開いている間に読めなくなった場合に備え、exportData 側で確かめ直す
        do {
            let data = try SecureItemsTransfer.exportData(using: AppEnvironment.current.secureMenuService)
            runTransferWork({
                try SecureItemsTransfer.writeOwnerOnly(SecureItemsTransfer.seal(data, password: password), to: url)
            }, completion: { [weak self] result in
                switch result {
                case .success:
                    if let completion = completion { return completion() }
                    NSAlert.showNotice(message: L10n.exportSecureItems, informative: L10n.exportedSecureItems,
                                       style: .informational, for: self?.openWindow)
                case .failure(let error):
                    self?.showTransferError(error)
                }
            })
        } catch {
            showTransferError(error)
        }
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
        panel.allowedContentTypes = [Self.encryptedContentType, .json]
        panel.allowsMultipleSelection = false
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            self?.openImportFile(at: url)
        }
    }

    private func openImportFile(at url: URL) {
        do {
            let data = try Data(contentsOf: url)
            if SecureItemsTransfer.requiresPassword(data) {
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
            self?.runTransferWork({ try SecureItemsTransfer.open(data, password: password) }, completion: { result in
                switch result {
                case .success(let plain): self?.importDecryptedItems(from: plain)
                case .failure:            self?.askImportPassword(for: data, failedBefore: true)
                }
            })
        }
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

    /// 暗号化ファイルの種類（拡張子 `.enc`）
    private static var encryptedContentType: UTType {
        return UTType(filenameExtension: CryptoService.encryptedExtension) ?? .data
    }

    /// 閉じられていないウィンドウ。閉じた後にシートを出すと、認証なしで画面が戻るおそれがある
    var openWindow: NSWindow? {
        guard let window = view.window, window.isVisible || window.isMiniaturized else { return nil }
        return window
    }

    /// 鍵の導出と暗号化は時間がかかるので裏で行い、結果をメインスレッドへ返す
    private func runTransferWork<Output>(_ work: @escaping () throws -> Output,
                                         completion: @escaping (Result<Output, Error>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result(catching: work)
            DispatchQueue.main.async { completion(result) }
        }
    }

    private func showTransferError(_ error: Error) {
        NSAlert.showNotice(message: L10n.secureInfo,
                           informative: error.localizedDescription,
                           for: openWindow)
    }
}
