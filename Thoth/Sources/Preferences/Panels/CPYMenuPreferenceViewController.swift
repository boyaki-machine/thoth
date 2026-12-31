//
//  CPYMenuPreferenceViewController.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// 環境設定「メニュー」。一覧の見せ方
final class CPYMenuPreferenceViewController: PreferencePaneViewController {

    private typealias Key = Constants.UserDefaults

    /// 指定した設定がオンのときだけ使える部品にする
    private func when(_ key: String) -> () -> Bool {
        return { [weak self] in self?.defaults.bool(forKey: key) ?? false }
    }

    override func buildContent() {
        addSection(L10n.prefList, rows: [
            PreferenceRowView(title: L10n.prefInlineItems,
                              controls: [makeNumberField(Key.numberOfItemsPlaceInline), makeUnit(L10n.prefUnitItems)]),
            PreferenceRowView(title: L10n.prefGroupItems,
                              controls: [makeNumberField(Key.numberOfItemsPlaceInsideFolder), makeUnit(L10n.prefUnitItems)]),
            PreferenceRowView(title: L10n.prefTitleLength,
                              controls: [makeNumberField(Key.maxMenuItemTitleLength), makeUnit(L10n.prefUnitChars)])
        ])
        addSection(L10n.prefNumbersAndIcons, rows: [
            PreferenceRowView(title: L10n.prefMarkNumbers, controls: [makeSwitch(Key.menuItemsAreMarkedWithNumbers)]),
            PreferenceRowView(title: L10n.prefNumericKeys, controls: [makeSwitch(Key.addNumericKeyEquivalents)]),
            PreferenceRowView(title: L10n.prefStartWithZero, controls: [makeSwitch(Key.menuItemsTitleStartWithZero)]),
            PreferenceRowView(title: L10n.prefShowIcons, controls: [makeSwitch(Key.showIconInTheMenu)])
        ])
        let times = NSTextField(labelWithString: "×")
        times.textColor = .secondaryLabelColor
        addSection(L10n.prefPreview, rows: [
            PreferenceRowView(title: L10n.prefShowImage, controls: [
                makeNumberField(Key.thumbnailWidth, enabledWhen: when(Key.showImageInTheMenu)), times,
                makeNumberField(Key.thumbnailHeight, enabledWhen: when(Key.showImageInTheMenu)),
                makeUnit("px"), makeSwitch(Key.showImageInTheMenu)
            ]),
            PreferenceRowView(title: L10n.prefShowColor, controls: [makeSwitch(Key.showColorPreviewInTheMenu)]),
            PreferenceRowView(title: L10n.prefShowToolTip, controls: [
                makeNumberField(Key.maxLengthOfToolTip, enabledWhen: when(Key.showToolTipOnMenuItem)),
                makeUnit(L10n.prefUnitChars), makeSwitch(Key.showToolTipOnMenuItem)
            ])
        ])
        addSection(L10n.prefClearSection, rows: [
            PreferenceRowView(title: L10n.prefShowClearItem, controls: [makeSwitch(Key.addClearHistoryMenuItem)]),
            PreferenceRowView(title: L10n.prefConfirmClear, controls: [makeSwitch(Key.showAlertBeforeClearHistory)])
        ])
    }
}
