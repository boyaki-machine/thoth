//
//  CPYSecureInfoSplitViewController+Vault.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

// MARK: - Secure Enclave での保護
//
// オン・オフと回復キーの段取り。保存形式と検証は `SecureMenuService+Vault.swift` にある。
//
// このウィンドウは開いたまま席を離れることがあるので、保護を弱める・鍵を作り直す操作の前には
// 必ず本人確認を通す（認証から 30 秒以内は省かれる）。
extension CPYSecureInfoSplitViewController {

    private var service: SecureMenuService { AppEnvironment.current.secureMenuService }

    /// 保護の設定を開けるか。読み取り専用でも、回復キーを入れ直す入口としては開ける
    var allowsVault: Bool {
        return service.needsRecoveryKey || (allowsTransfer && (service.canUseVault || service.isVaultEnabled))
    }

    func presentVault() {
        guard allowsVault, let window = view.window else { NSSound.beep(); return }
        if service.needsRecoveryKey { return presentVaultRecovery() }
        window.makeFirstResponder(nil)
        guard commitIfNeeded() else { return }
        if service.isVaultEnabled { presentVaultOptions(for: window) } else { presentVaultIntroduction() }
    }

    // MARK: - Turn On

    private func presentVaultIntroduction() {
        guard let window = openWindow else { return }
        let alert = Self.makeVaultAlert(L10n.vaultIntroduction,
                                        buttons: [L10n.vaultContinue, L10n.vaultExportFirst, L10n.cancel])
        alert.beginSheetModal(for: window) { [weak self] response in
            switch response {
            case .alertFirstButtonReturn:  self?.presentNewRecoveryKey()
            case .alertSecondButtonReturn: self?.presentExport { self?.presentVaultIntroduction() }
            default: break
            }
        }
    }

    /// 新しい回復キーを見せ、控えたものを入力してもらってから、鍵を作って切り替える
    private func presentNewRecoveryKey() {
        guard let window = openWindow else { return }
        RecoveryKeyDisplayPrompt(recoveryKey: RecoveryKey()).present(for: window) { [weak self] key in
            self?.confirmNewRecoveryKey(key, failedBefore: false)
        }
    }

    private func confirmNewRecoveryKey(_ key: RecoveryKey, failedBefore: Bool) {
        guard let window = openWindow else { return }
        RecoveryKeyEntryPrompt(purpose: .confirm, failedBefore: failedBefore).present(for: window) { [weak self] entered in
            guard entered == key else {
                self?.confirmNewRecoveryKey(key, failedBefore: true)
                return
            }
            self?.changeVault { service in
                try service.enableVault(recoveryKey: key) ? L10n.vaultTurnedOn : L10n.vaultLeftovers
            }
        }
    }

    // MARK: - Options

    private func presentVaultOptions(for window: NSWindow) {
        let alert = Self.makeVaultAlert(L10n.vaultOnDescription, buttons: [
            L10n.close, L10n.vaultCheckAction, L10n.vaultRenewAction, L10n.vaultTurnOffAction
        ])
        // オンにした後で Secure Enclave を使えなくなった Mac では、作り直せない
        alert.buttons[2].isEnabled = service.canUseVault
        alert.beginSheetModal(for: window) { [weak self] response in
            switch response.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue {
            case 1: self?.checkRecoveryKey(failedBefore: false)
            case 2: self?.presentNewRecoveryKey()
            case 3: self?.confirmTurnOff()
            default: break
            }
        }
    }

    private func checkRecoveryKey(failedBefore: Bool) {
        guard let window = openWindow else { return }
        RecoveryKeyEntryPrompt(purpose: .check, failedBefore: failedBefore).present(for: window) { [weak self] key in
            guard let self = self else { return }
            guard self.service.isCurrentRecoveryKey(key) else { return self.checkRecoveryKey(failedBefore: true) }
            self.showVaultNotice(L10n.vaultRecoveryKeyMatched, style: .informational)
        }
    }

    private func confirmTurnOff() {
        guard let window = openWindow else { return }
        NSAlert.showConfirmation(message: L10n.vaultTitle, informative: L10n.vaultTurnOffWarning,
                                 confirmTitle: L10n.vaultTurnOffAction, cancelTitle: L10n.cancel,
                                 for: window) { [weak self] in
            self?.changeVault { service in
                try service.disableVault()
                return L10n.vaultTurnedOff
            }
        }
    }

    // MARK: - Recovery

    /// この Mac の鍵で開けないときに、回復キーを入力してもらう。
    /// 取り消しても、何も変わらず読み取り専用のまま残る（⋯ メニューからやり直せる）
    func presentVaultRecovery(failedBefore: Bool = false) {
        guard let window = openWindow else { return }
        RecoveryKeyEntryPrompt(purpose: .recover, failedBefore: failedBefore).present(for: window) { [weak self] key in
            guard let self = self else { return }
            guard self.service.isCurrentRecoveryKey(key) else { return self.presentVaultRecovery(failedBefore: true) }
            self.changeVault { service in
                try service.recoverVault(with: key) ? L10n.vaultRecovered : L10n.vaultRecoveredUnprotected
            }
        }
    }

    // MARK: - Helpers

    /// 本人確認を通してから切り替え、結果を知らせる
    private func changeVault(_ change: @escaping (SecureMenuService) throws -> String) {
        service.authenticate(reason: L10n.vaultAuthenticationReason) { [weak self] success in
            guard success, let self = self, self.openWindow != nil else { return }
            // 認証の画面を出している間に打たれた内容があれば、先に確定させる
            guard self.editor.isReadOnly || self.commitIfNeeded() else { return }
            do {
                let message = try self.performLocalChange { Result { try change(self.service) } }.get()
                self.reloadItems()
                self.showVaultNotice(message, style: .informational)
            } catch {
                let isUnrestored = (error as? SecureMenuService.VaultChangeError) == .rollbackFailed
                self.showVaultNotice(isUnrestored ? L10n.vaultRollbackFailed : L10n.vaultFailed, style: .warning)
            }
        }
    }

    private func showVaultNotice(_ text: String, style: NSAlert.Style) {
        guard let window = openWindow else { return }
        NSAlert.showNotice(message: L10n.vaultTitle, informative: text, style: style, for: window)
    }

    static func makeVaultAlert(_ text: String, buttons: [String]) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = L10n.vaultTitle
        alert.informativeText = text
        alert.alertStyle = .informational
        buttons.forEach { alert.addButton(withTitle: $0) }
        return alert
    }
}
