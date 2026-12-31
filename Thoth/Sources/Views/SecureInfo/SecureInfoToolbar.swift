//
//  SecureInfoToolbar.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// セキュア情報ウィンドウの上部に並べる、ウィンドウ全体の操作。
/// 取り消し・やり直しと、右端の ☰ メニュー（設定・インポート・エクスポート）
final class SecureInfoToolbar: NSObject, NSToolbarDelegate {

    var onUndo: (() -> Void)?
    var onRedo: (() -> Void)?
    var onImport: (() -> Void)?
    var onExport: (() -> Void)?
    var onSettings: (() -> Void)?

    let undoButton = NSButton()
    let redoButton = NSButton()
    let menuButton = NSPopUpButton(frame: .zero, pullsDown: true)

    private static let identifiers: [NSToolbarItem.Identifier] = ["undo", "redo", "menu"].map { .init($0) }

    override init() {
        super.init()
        configure(undoButton, symbol: "arrow.uturn.backward", action: #selector(undoTapped))
        configure(redoButton, symbol: "arrow.uturn.forward", action: #selector(redoTapped))
        setupMenu()
        update(undo: nil, redo: nil, isReadOnly: false)
    }

    func makeToolbar() -> NSToolbar {
        let toolbar = NSToolbar(identifier: "SecureInfoToolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        return toolbar
    }

    // MARK: - State

    func update(undo: SecureInfoUndoAction?, redo: SecureInfoUndoAction?, isReadOnly: Bool) {
        undoButton.isEnabled = undo != nil
        redoButton.isEnabled = redo != nil
        undoButton.toolTip = ShortcutHint.toolTip(Self.undoTitle(for: undo), "⌘Z")
        redoButton.toolTip = ShortcutHint.toolTip(Self.redoTitle(for: redo), "⇧⌘Z")
        undoButton.setAccessibilityLabel(Self.undoTitle(for: undo))
        redoButton.setAccessibilityLabel(Self.redoTitle(for: redo))
        menuButton.isEnabled = !isReadOnly
    }

    /// 取り消しの表示名（純粋関数）。戻せるものがあれば何が戻るのかを見せる
    static func undoTitle(for action: SecureInfoUndoAction?) -> String {
        return L10n.secureInfoUndoFormat(action?.localizedName ?? "")
    }

    static func redoTitle(for action: SecureInfoUndoAction?) -> String {
        return L10n.secureInfoRedoFormat(action?.localizedName ?? "")
    }

    /// ⌘ を押している間に出す札
    var shortcutHints: [ShortcutHint] {
        return [ShortcutHint(undoButton, "⌘Z"), ShortcutHint(redoButton, "⇧⌘Z"), ShortcutHint(menuButton, "⌘,")]
    }

    // MARK: - Setup

    private func configure(_ button: NSButton, symbol: String, action: Selector) {
        button.title = ""
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        button.imagePosition = .imageOnly
        button.bezelStyle = .texturedRounded
        button.target = self
        button.action = action
    }

    private func setupMenu() {
        menuButton.bezelStyle = .texturedRounded
        menuButton.imagePosition = .imageOnly
        (menuButton.cell as? NSPopUpButtonCell)?.arrowPosition = .noArrow
        menuButton.toolTip = L10n.secureInfoToolbarMenu
        menuButton.setAccessibilityLabel(L10n.secureInfoToolbarMenu)
        let menu = NSMenu()
        // pullsDown のポップアップは先頭項目がボタンの表示になる
        let title = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        title.image = NSImage(systemSymbolName: "line.3.horizontal", accessibilityDescription: L10n.secureInfoToolbarMenu)
        menu.addItem(title)
        for (title, key, action) in [(L10n.secureInfoToolbarSettings, ",", #selector(settingsSelected)),
                                     (L10n.importSecureItems, "", #selector(importSelected)),
                                     (L10n.exportSecureItems, "", #selector(exportSelected))] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = self
            menu.addItem(item)
        }
        menu.insertItem(.separator(), at: 2)
        menuButton.menu = menu
    }

    @objc private func undoTapped() { onUndo?() }
    @objc private func redoTapped() { onRedo?() }
    @objc private func settingsSelected() { onSettings?() }
    @objc private func importSelected() { onImport?() }
    @objc private func exportSelected() { onExport?() }

    // MARK: - NSToolbarDelegate

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        return Self.identifiers + [.flexibleSpace]
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        return [.flexibleSpace] + Self.identifiers
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard let index = Self.identifiers.firstIndex(of: itemIdentifier) else { return nil }
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.view = [undoButton, redoButton, menuButton][index]
        item.label = [Self.undoTitle(for: nil), Self.redoTitle(for: nil), L10n.secureInfoToolbarMenu][index]
        return item
    }
}
