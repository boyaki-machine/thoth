//
//  SecureInfoToolbar.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// セキュア情報ウィンドウの上部に並べる、ウィンドウ全体の操作。
/// アイテムの追加、取り消し・やり直し、読み込み・書き出し、設定
final class SecureInfoToolbar: NSObject, NSToolbarDelegate {

    var onAddItem: (() -> Void)?
    var onUndo: (() -> Void)?
    var onRedo: (() -> Void)?
    var onImport: (() -> Void)?
    var onExport: (() -> Void)?
    var onSettings: (() -> Void)?

    let addButton = NSButton()
    let undoButton = NSButton()
    let redoButton = NSButton()
    let transferButton = NSPopUpButton(frame: .zero, pullsDown: true)
    let settingsButton = NSButton()

    private static let views: [NSToolbarItem.Identifier] = ["addItem", "undo", "redo", "transfer", "settings"].map { .init($0) }

    override init() {
        super.init()
        configure(addButton, title: L10n.secureInfoToolbarAddItem, symbol: "plus",
                  toolTip: ShortcutHint.toolTip(L10n.addSecureItem, "⌘N"), action: #selector(addItemTapped))
        configure(undoButton, title: "", symbol: "arrow.uturn.backward", toolTip: "", action: #selector(undoTapped))
        configure(redoButton, title: "", symbol: "arrow.uturn.forward", toolTip: "", action: #selector(redoTapped))
        configure(settingsButton, title: L10n.secureInfoToolbarSettings, symbol: "gearshape",
                  toolTip: ShortcutHint.toolTip(L10n.secureInfoSettings, "⌘,"), action: #selector(settingsTapped))
        setupTransferMenu()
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
        addButton.isEnabled = !isReadOnly
        undoButton.isEnabled = undo != nil
        redoButton.isEnabled = redo != nil
        undoButton.toolTip = ShortcutHint.toolTip(Self.undoTitle(for: undo), "⌘Z")
        redoButton.toolTip = ShortcutHint.toolTip(Self.redoTitle(for: redo), "⇧⌘Z")
        undoButton.setAccessibilityLabel(Self.undoTitle(for: undo))
        redoButton.setAccessibilityLabel(Self.redoTitle(for: redo))
        transferButton.isEnabled = !isReadOnly
        settingsButton.isEnabled = !isReadOnly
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
        return [ShortcutHint(addButton, "⌘N"), ShortcutHint(undoButton, "⌘Z"),
                ShortcutHint(redoButton, "⇧⌘Z"), ShortcutHint(settingsButton, "⌘,")]
    }

    // MARK: - Setup

    private func configure(_ button: NSButton, title: String, symbol: String, toolTip: String, action: Selector) {
        button.title = title
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        button.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
        button.bezelStyle = .texturedRounded
        button.toolTip = toolTip
        button.target = self
        button.action = action
    }

    private func setupTransferMenu() {
        transferButton.bezelStyle = .texturedRounded
        let menu = NSMenu()
        // pullsDown のポップアップは先頭項目がボタンの表示名になる
        let title = NSMenuItem(title: L10n.secureInfoToolbarTransfer, action: nil, keyEquivalent: "")
        title.image = NSImage(systemSymbolName: "arrow.up.arrow.down", accessibilityDescription: nil)
        menu.addItem(title)
        for (title, action) in [(L10n.importSecureItems, #selector(importSelected)), (L10n.exportSecureItems, #selector(exportSelected))] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        transferButton.menu = menu
    }

    @objc private func addItemTapped() { onAddItem?() }
    @objc private func undoTapped() { onUndo?() }
    @objc private func redoTapped() { onRedo?() }
    @objc private func settingsTapped() { onSettings?() }
    @objc private func importSelected() { onImport?() }
    @objc private func exportSelected() { onExport?() }

    // MARK: - NSToolbarDelegate

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        return Self.views + [.flexibleSpace]
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        return [.flexibleSpace] + Self.views
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        let buttons = [addButton, undoButton, redoButton, transferButton, settingsButton]
        guard let index = Self.views.firstIndex(of: itemIdentifier) else { return nil }
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.view = buttons[index]
        item.label = [L10n.secureInfoToolbarAddItem, Self.undoTitle(for: nil), Self.redoTitle(for: nil),
                      L10n.secureInfoToolbarTransfer, L10n.secureInfoToolbarSettings][index]
        // 幅が足りないときも、設定と読み込み・書き出しを最後まで残す
        item.visibilityPriority = index >= 3 ? .high : .standard
        // 入り切らずに » へ入ったときも、押せるようにする
        if let action = buttons[index].action, buttons[index] !== transferButton {
            let menuItem = NSMenuItem(title: item.label, action: action, keyEquivalent: "")
            menuItem.target = self
            item.menuFormRepresentation = menuItem
        }
        return item
    }
}
