//
//  CPYAboutPreferenceViewController.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// 環境設定「Thoth について」。バージョン、フォーク元への謝辞、ライセンス。
///
/// リリース年月日は Info.plist の ThothReleaseDate から取得する。この値はリリースビルド
/// （scripts/make_dmg.sh）が git のバージョンタグ日付をビルド設定 THOTH_RELEASE_DATE として
/// 注入する。タグの無い開発ビルドでは空になり、リリース日は表示されない
final class CPYAboutPreferenceViewController: PreferencePaneViewController {

    /// 部品の識別子（テストから対象を特定するために付ける）
    enum ViewID {
        static let icon        = NSUserInterfaceItemIdentifier("about.icon")
        static let version     = NSUserInterfaceItemIdentifier("about.version")
        static let licenses    = NSUserInterfaceItemIdentifier("about.licenses")
    }

    /// 「バージョン 1.6.6（リリース日: …）」の表記（純粋関数）
    static func versionText(version: String, releaseDate: String?) -> String {
        let base = L10n.prefVersionFormat(version)
        let date = releaseDate?.trimmingCharacters(in: .whitespaces) ?? ""
        return date.isEmpty ? base : "\(base)  ·  \(L10n.versionReleaseDate(date))"
    }

    override func buildContent() {
        // NSApp.applicationIconImage は OS が付ける角丸スクエアの下地込みで返るため、
        // 透過背景のクリップボード画像アセット（AppIconArtwork）を直接表示する
        let iconView = NSImageView()
        iconView.identifier = ViewID.icon
        iconView.image = NSImage(named: "AppIconArtwork")
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.widthAnchor.constraint(equalToConstant: 84).isActive = true
        iconView.heightAnchor.constraint(equalToConstant: 84).isActive = true

        let nameLabel = NSTextField(labelWithString: Constants.Application.name)
        nameLabel.font = .systemFont(ofSize: 22, weight: .semibold)
        let releaseDate = Bundle.main.object(forInfoDictionaryKey: "ThothReleaseDate") as? String
        let versionLabel = NSTextField(labelWithString: Self.versionText(version: Bundle.main.appVersion ?? "", releaseDate: releaseDate))
        versionLabel.identifier = ViewID.version
        versionLabel.textColor = .secondaryLabelColor
        versionLabel.isSelectable = true

        let header = NSStackView(views: [iconView, nameLabel, versionLabel])
        header.orientation = .vertical
        header.alignment = .centerX
        header.spacing = 6
        addFullWidth(header)
        stack.setCustomSpacing(18, after: header)

        addSection(L10n.prefRespect, rows: [makeTextRow(L10n.updatesRespectMessage)])
        let openButton = NSButton(title: L10n.keyGuideOpen, target: self, action: #selector(openOriginalRepository))
        openButton.toolTip = Constants.Application.originalRepositoryURL.absoluteString
        let licensesButton = NSButton(title: L10n.betaDebugLogShow, target: self, action: #selector(openThirdPartyLicenses))
        licensesButton.identifier = ViewID.licenses
        addSection(L10n.prefLinks, rows: [
            PreferenceRowView(title: L10n.prefOriginalRepository, controls: [openButton]),
            PreferenceRowView(title: L10n.thirdPartyLicenses, controls: [licensesButton])
        ])
    }

    private func makeTextRow(_ text: String) -> NSView {
        let label = NSTextField(wrappingLabelWithString: text)
        label.translatesAutoresizingMaskIntoConstraints = false
        let row = NSView()
        row.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: row.topAnchor, constant: 10),
            label.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -10),
            label.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -12)
        ])
        return row
    }

    // MARK: - Actions

    @objc private func openOriginalRepository() {
        NSWorkspace.shared.open(Constants.Application.originalRepositoryURL)
    }

    @objc private func openThirdPartyLicenses() {
        CPYThirdPartyLicensesWindowController.shared.showWindow(self)
    }
}
