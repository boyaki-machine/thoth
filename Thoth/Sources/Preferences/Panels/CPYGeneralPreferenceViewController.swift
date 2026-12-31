//
//  CPYGeneralPreferenceViewController.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// 環境設定「一般」
final class CPYGeneralPreferenceViewController: PreferencePaneViewController {

    override func buildContent() {
        addSection(L10n.prefBehavior, rows: [
            PreferenceRowView(title: L10n.prefLaunchAtLogin, controls: [makeSwitch(Constants.UserDefaults.loginItem)]),
            PreferenceRowView(title: L10n.prefPasteAfterSelection, note: L10n.prefPasteAfterSelectionNote,
                              controls: [makeSwitch(Constants.UserDefaults.inputPasteCommand)])
        ])
        let icons = [
            PreferencePopUp.Item(title: L10n.prefIconFilled, value: 1, image: Self.menuIcon(Asset.statusbarMenuBlack.image)),
            PreferencePopUp.Item(title: L10n.prefIconOutline, value: 2, image: Self.menuIcon(Asset.statusbarMenuWhite.image)),
            PreferencePopUp.Item(title: L10n.prefIconNone, value: 0)
        ]
        addSection(L10n.prefAppearance, rows: [
            PreferenceRowView(title: L10n.prefStatusIcon, controls: [makePopUp(Constants.UserDefaults.showStatusItem, items: icons)])
        ])
    }

    /// ダークモードでも見えるよう、文字と同じ色で描かせる
    private static func menuIcon(_ image: NSImage) -> NSImage? {
        let icon = image.copy() as? NSImage
        icon?.isTemplate = true
        icon?.size = NSSize(width: 14, height: 14)
        return icon
    }
}
