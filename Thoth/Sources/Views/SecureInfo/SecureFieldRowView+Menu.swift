//
//  SecureFieldRowView+Menu.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

// MARK: - Action menu
//
// 行の ⋯ と右クリックで出すメニュー。
//
// 毎日使う「表示・コピー・開く」だけを行に並べ、残りはここへ集める。
// 「いつも伏せ字にする」は保存される設定で、👁 の一時的な表示とは役割が違う。
// 以前は 🔒 と 👁 を並べていたが、どちらも「見える / 見えない」を切り替える
// ボタンに見えて区別がつかなかった。
//
// 削除をここへ入れたので、コピー ⧉ を狙って誤って削除することも起きない。
extension SecureFieldRowView {

    /// メニューを組み立てる。出せる操作が無ければ nil
    func makeActionMenu() -> NSMenu? {
        let menu = NSMenu()
        menu.autoenablesItems = false

        if !isReadOnly && field.kind.allowsPasswordToggle {
            let mask = makeMenuItem(L10n.secureInfoAlwaysMask, #selector(maskTapped))
            mask.state = field.isPassword ? .on : .off
            menu.addItem(mask)
        }
        // メモはもともとセキュアメニューに出ないので、効かない項目を見せない
        if !isReadOnly && field.kind.isVisibleInPicker {
            let hide = makeMenuItem(L10n.secureInfoHideInPicker, #selector(pickerVisibilityTapped))
            hide.state = field.isHiddenInPicker ? .on : .off
            menu.addItem(hide)
        }
        // 履歴の閲覧は破壊的でないので読み取り専用でも出す。
        // 履歴が無い行では項目ごと出さない（押しても何も起きない項目を見せない）
        if hasValueHistory {
            let history = makeMenuItem(L10n.valueHistory, #selector(historyTapped))
            history.state = isHistoryExpanded ? .on : .off
            menu.addItem(history)
        }

        if !isReadOnly {
            if !menu.items.isEmpty { menu.addItem(NSMenuItem.separator()) }
            // キーの表記は案内のため。実際の処理はウィンドウ側（keyAction）が行う
            menu.addItem(makeMenuItem(L10n.secureInfoMoveUp, #selector(moveUpSelected), key: "k"))
            menu.addItem(makeMenuItem(L10n.secureInfoMoveDown, #selector(moveDownSelected), key: "j"))
            menu.addItem(NSMenuItem.separator())

            let delete = makeMenuItem(L10n.secureInfoRemoveField, #selector(deleteTapped))
            delete.attributedTitle = NSAttributedString(string: L10n.secureInfoRemoveField, attributes: [
                .foregroundColor: NSColor.systemRed,
                .font: NSFont.menuFont(ofSize: 0)
            ])
            menu.addItem(delete)
        }
        return menu.items.isEmpty ? nil : menu
    }

    private func makeMenuItem(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        if !key.isEmpty { item.keyEquivalentModifierMask = .control }
        item.target = self
        return item
    }

    /// ⋯ を押したとき。ボタンの真下に開く
    @objc func moreTapped() {
        guard let menu = makeActionMenu() else { return }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: moreButton.bounds.maxY + 4), in: moreButton)
    }

    // MARK: - Actions

    @objc func maskTapped() {
        onMaskToggled?(self, !field.isPassword)
    }

    @objc func pickerVisibilityTapped() {
        onPickerVisibilityToggled?(self, !field.isHiddenInPicker)
    }

    @objc func deleteTapped() {
        onDelete?(self)
    }

    @objc func historyTapped() {
        toggleHistory()
    }

    @objc func moveUpSelected() {
        onMove?(self, -1)
    }

    @objc func moveDownSelected() {
        onMove?(self, 1)
    }
}
