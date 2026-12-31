//
//  SecureVaultFlow.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// Secure Enclave での保護の、オン・オフと回復キーの段取り。
///
/// 環境設定（オン・オフ、回復キー）とセキュア情報ウィンドウ（この Mac の鍵で開けないときの回復）から使う。
/// 保存形式と検証は `SecureMenuService+Vault.swift` にある。
/// 保存内容を変える操作の前には、必ず本人確認を通す（認証から 30 秒以内は省かれる）
final class SecureVaultFlow {

    private let window: () -> NSWindow?
    private let onChange: () -> Void
    private lazy var exportFlow = SecureExportFlow(window: window, authenticates: true)

    private var service: SecureMenuService { AppEnvironment.current.secureMenuService }
    /// 閉じられていないウィンドウ。閉じた後に続きのシートを出さない
    private var openWindow: NSWindow? {
        guard let window = window(), window.isVisible || window.isMiniaturized else { return nil }
        return window
    }

    /// - Parameter onChange: 保存内容が切り替わった後に呼ぶ（取り消しや失敗では呼ばない）
    init(window: @escaping () -> NSWindow?, onChange: @escaping () -> Void) {
        self.window = window
        self.onChange = onChange
    }

    /// 切り替えスイッチの操作を受ける。取り消されたら何も変えない
    func setEnabled(_ isOn: Bool) {
        // 表示用の目印が実際の形式と食い違っていたら、目印だけを直す
        guard service.isVaultEnabled != isOn else {
            service.refreshVaultMark()
            onChange()
            return
        }
        if isOn { introduce() } else { confirmTurnOff() }
    }

    // MARK: - Turn On

    private func introduce() {
        guard let window = openWindow else { return }
        Self.makeIntroduction().beginSheetModal(for: window) { [weak self] response in
            switch response {
            case .alertFirstButtonReturn:  self?.renewRecoveryKey()
            case .alertSecondButtonReturn: self?.exportFlow.present { self?.introduce() }
            default: break
            }
        }
    }

    static func makeIntroduction() -> NSAlert {
        let alert = NSAlert()
        alert.messageText = L10n.vaultTitle
        alert.informativeText = L10n.vaultIntroduction
        alert.alertStyle = .informational
        [L10n.vaultContinue, L10n.vaultExportFirst, L10n.cancel].forEach { alert.addButton(withTitle: $0) }
        return alert
    }

    /// 新しい回復キーを見せ、控えたものを入力してもらってから、鍵をすべて作って切り替える。
    /// すでにオンなら、回復キーの作り直しになる
    func renewRecoveryKey() {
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
            self?.change { service in
                try service.enableVault(recoveryKey: key) ? L10n.vaultTurnedOn : L10n.vaultLeftovers
            }
        }
    }

    // MARK: - Turn Off

    private func confirmTurnOff() {
        guard let window = openWindow else { return }
        NSAlert.showConfirmation(message: L10n.vaultTitle, informative: L10n.vaultTurnOffWarning,
                                 confirmTitle: L10n.vaultTurnOffAction, cancelTitle: L10n.cancel,
                                 for: window) { [weak self] in
            self?.change { service in
                try service.disableVault()
                return L10n.vaultTurnedOff
            }
        }
    }

    // MARK: - Recovery Key

    /// 控えてある回復キーが今も使えるかを確かめる。何も変えない
    func checkRecoveryKey(failedBefore: Bool = false) {
        guard let window = openWindow else { return }
        RecoveryKeyEntryPrompt(purpose: .check, failedBefore: failedBefore).present(for: window) { [weak self] key in
            guard let self = self else { return }
            guard self.service.isCurrentRecoveryKey(key) else { return self.checkRecoveryKey(failedBefore: true) }
            self.showNotice(L10n.vaultRecoveryKeyMatched, style: .informational)
        }
    }

    /// この Mac の鍵で開けないときに、回復キーを入力してもらう。取り消しても何も変わらない
    func recover(failedBefore: Bool = false) {
        guard let window = openWindow else { return }
        RecoveryKeyEntryPrompt(purpose: .recover, failedBefore: failedBefore).present(for: window) { [weak self] key in
            guard let self = self else { return }
            guard self.service.isCurrentRecoveryKey(key) else { return self.recover(failedBefore: true) }
            self.change { service in
                try service.recoverVault(with: key) ? L10n.vaultRecovered : L10n.vaultRecoveredUnprotected
            }
        }
    }

    // MARK: - Helpers

    /// 本人確認を通してから切り替え、結果を知らせる
    private func change(_ body: @escaping (SecureMenuService) throws -> String) {
        service.authenticate(reason: L10n.vaultAuthenticationReason) { [weak self] success in
            guard success, let self = self, let window = self.openWindow else { return }
            // 認証の画面にフォーカスが移っているので、元のウィンドウへ戻す
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            do {
                let message = try body(self.service)
                self.onChange()
                self.showNotice(message, style: .informational)
            } catch {
                // この Mac の鍵で開けないために失敗したのなら、回復キーを入力してもらう
                if self.service.needsRecoveryKey { return self.recover() }
                let isUnrestored = (error as? SecureMenuService.VaultChangeError) == .rollbackFailed
                self.showNotice(isUnrestored ? L10n.vaultRollbackFailed : L10n.vaultFailed, style: .warning)
            }
        }
    }

    private func showNotice(_ text: String, style: NSAlert.Style) {
        guard let window = openWindow else { return }
        NSAlert.showNotice(message: L10n.vaultTitle, informative: text, style: style, for: window)
    }
}
