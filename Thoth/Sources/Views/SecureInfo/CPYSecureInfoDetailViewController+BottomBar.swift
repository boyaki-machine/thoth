//
//  CPYSecureInfoDetailViewController+BottomBar.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

// MARK: - Bottom Bar
//
// 右ペイン下端の操作列。
//
// ```
// [＋ フィールドを追加▾] [パスワード生成...]            自動で保存されます
// ```
//
// ウィンドウを閉じるボタンは置かない。閉じる操作は macOS の標準
// （左上のボタン・⌘W・Esc）だけで足り、下端は追加系の操作に絞る。
extension CPYSecureInfoDetailViewController {

    /// フィールド追加メニューとボトムバーを組み立てる
    func setupBottomBar() {
        addFieldButton.pullsDown = true
        let menu = NSMenu()
        // pullsDown のポップアップは先頭項目がボタンの表示名になる
        let titleItem = NSMenuItem(title: L10n.secureInfoAddField, action: nil, keyEquivalent: "")
        titleItem.image = NSImage(systemSymbolName: "plus", accessibilityDescription: nil)
        menu.addItem(titleItem)
        for template in SecureInfoFieldTemplate.allCases {
            let menuItem = NSMenuItem(title: template.menuTitle,
                                      action: #selector(addFieldSelected(_:)), keyEquivalent: "")
            menuItem.target = self
            menuItem.representedObject = template.rawValue
            // 選択パネルに出すものと、見るだけのものを線で分ける
            if template.isHiddenInPicker { menu.addItem(NSMenuItem.separator()) }
            menu.addItem(menuItem)
        }
        // TOTP は値を打ち込むのではなく取り込み画面を開くので、線で分ける
        menu.addItem(NSMenuItem.separator())
        let totpItem = NSMenuItem(title: L10n.addTOTP, action: #selector(addTOTPSelected), keyEquivalent: "")
        totpItem.target = self
        menu.addItem(totpItem)
        addFieldButton.menu = menu
        addFieldButton.toolTip = "⇧⌘N"

        // 廃止した管理ウィンドウの編集シートと同じ文言・同じ役割。
        // あちらは生成値を手でコピペさせていたが、こちらは選択中のフィールドへ直接入れる
        generatePasswordButton.title = "\(L10n.passwordGenerator)..."
        generatePasswordButton.bezelStyle = .rounded
        generatePasswordButton.image = NSImage(systemSymbolName: "key", accessibilityDescription: nil)
        generatePasswordButton.imagePosition = .imageLeading
        generatePasswordButton.toolTip = "⌘G"
        generatePasswordButton.target = self
        generatePasswordButton.action = #selector(generatePasswordSelected)

        bottomBarStackView.orientation = .horizontal
        bottomBarStackView.spacing = Layout.rowSpacing
        bottomBarStackView.translatesAutoresizingMaskIntoConstraints = false
        [addFieldButton, generatePasswordButton].forEach {
            bottomBarStackView.addArrangedSubview($0)
        }
        view.addSubview(bottomBarStackView)

        guideLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        guideLabel.alignment = .right
        guideLabel.lineBreakMode = .byTruncatingTail
        guideLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        guideLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(guideLabel)
        updateGuide(showsKeys: false)
    }

    /// 右端の案内を切り替える
    func updateGuide(showsKeys: Bool) {
        guideLabel.stringValue = showsKeys ? L10n.secureInfoKeyGuide : L10n.secureInfoAutosaved
        guideLabel.textColor = showsKeys ? .labelColor : .secondaryLabelColor
    }

    /// ボトムバーの追加系ボタンをまとめて出し入れする。
    /// 選択が無いとき・読み取り専用のときは、自動保存の案内も出さない
    func setBottomBarButtonsHidden(_ hidden: Bool) {
        addFieldButton.isHidden = hidden
        generatePasswordButton.isHidden = hidden
        guideLabel.isHidden = hidden
    }

    /// フィールド追加のメニューを開く（⇧⌘N）
    func openAddFieldMenu() {
        guard !addFieldButton.isHidden else { NSSound.beep(); return }
        addFieldButton.performClick(nil)
    }

    // MARK: - Actions

    @objc func addFieldSelected(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let template = SecureInfoFieldTemplate(rawValue: raw) else { return }
        onAddFieldRequested?(template)
    }

    @objc func addTOTPSelected() {
        onAddTOTPRequested?()
    }

    @objc func generatePasswordSelected() {
        onGeneratePasswordRequested?()
    }
}
