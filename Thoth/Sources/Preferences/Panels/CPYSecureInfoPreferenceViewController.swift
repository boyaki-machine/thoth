//
//  CPYSecureInfoPreferenceViewController.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// 環境設定「セキュア情報」。Secure Enclave での保護のオン・オフと、回復キーの確認・作り直し。
///
/// ここは認証なしで開ける画面なので、**表示のためにセキュア情報の中身を読まない**
/// （オンかどうかは `SecureMenuService.isVaultMarked` で見る）
final class CPYSecureInfoPreferenceViewController: PreferencePaneViewController {

    private(set) lazy var protectionSwitch = makeSwitch(
        read: { [weak self] in self?.service.isVaultMarked ?? false },
        write: { [weak self] in self?.flow.setEnabled($0) },
        // オンにした後で Secure Enclave を使えなくなった場合も、オフには戻せるようにする
        enabledWhen: { [weak self] in self.map { $0.service.canUseVault || $0.service.isVaultMarked } ?? false })
    let checkButton = NSButton()
    let renewButton = NSButton()

    private lazy var flow = SecureVaultFlow(window: { [weak self] in self?.view.window },
                                            onChange: { [weak self] in self?.reloadControls() })
    private var service: SecureMenuService { AppEnvironment.current.secureMenuService }

    // MARK: - Layout

    override func buildContent() {
        for (button, title, action) in [(checkButton, L10n.vaultCheckAction, #selector(checkRecoveryKey)),
                                        (renewButton, L10n.vaultRenewAction, #selector(renewRecoveryKey))] {
            button.title = title
            button.bezelStyle = .rounded
            button.target = self
            button.action = action
        }
        addSection(L10n.vaultSection, rows: [
            PreferenceRowView(title: L10n.vaultTitle, note: service.canUseVault ? L10n.vaultNote : L10n.vaultUnavailable,
                              controls: [protectionSwitch]),
            PreferenceRowView(title: L10n.vaultRecoveryKey, note: L10n.vaultRecoveryKeyNote,
                              controls: [checkButton, renewButton])
        ])
    }

    /// スイッチは操作した時点では動かさず、切り替えが済んでから実際の状態に合わせる
    override func reloadControls() {
        super.reloadControls()
        let isOn = service.isVaultMarked
        checkButton.isEnabled = isOn
        renewButton.isEnabled = isOn && service.canUseVault
    }

    // MARK: - Actions

    @objc private func checkRecoveryKey() {
        flow.checkRecoveryKey()
    }

    @objc private func renewRecoveryKey() {
        flow.renewRecoveryKey()
    }
}
