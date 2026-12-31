//
//  CPYSnippetsEditorWindowController.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Econa77 on 2016/05/18.
//
//  Copyright © 2015-2018 Clipy Project.
//

import Cocoa
import KeyHolder
import Magnet

/// スニペット編集のキー操作の判定（純粋関数だけを置く。ウィンドウ無しで確かめられる）
enum SnippetEditorKeyAction: Equatable {
    case addSnippet
    case addFolder
    case delete
    /// 入力を終えて一覧へ戻る
    case endEditing
    case close

    /// - Parameters:
    ///   - isEditingText: 名前や本文を入力しているか
    ///   - yieldsKeys: 日本語などの変換中か、ショートカットを割り当て中か（キーはその操作に譲る）
    static func action(keyCode: UInt16, character: String?, modifiers: NSEvent.ModifierFlags,
                       isEditingText: Bool, yieldsKeys: Bool) -> SnippetEditorKeyAction? {
        guard !yieldsKeys else { return nil }
        let flags = modifiers.intersection([.command, .shift, .option, .control])
        switch (keyCode, character, flags) {
        case (53, _, []):                 return isEditingText ? .endEditing : .close
        case (_, "n", .command):          return .addSnippet
        case (_, "n", [.command, .shift]): return .addFolder
        // 本文の入力中の ⌘⌫ は、行の先頭まで消す標準の操作
        case (51, _, .command):           return isEditingText ? nil : .delete
        default:                          return nil
        }
    }
}

final class CPYSnippetsEditorWindowController: NSWindowController {

    // MARK: - Properties
    static let sharedController = CPYSnippetsEditorWindowController()

    // 同じクラスの拡張（+Layout / +OutlineView / +Transfer）から使うため internal
    let outlineView = NSOutlineView()
    let titleField = NSTextField()
    let enableSwitch = NSSwitch()
    let enableLabel = NSTextField(labelWithString: L10n.snippetShowInMenu)
    let textView = CPYPlaceHolderTextView()
    let textScrollView = NSScrollView()
    let folderCard = NSStackView()
    let folderShortcutRecordView = ShortcutRecordView()
    let detailView = NSView()
    let hintLabel = NSTextField(wrappingLabelWithString: "")
    let addButton = NSButton()
    let deleteButton = NSButton()
    let moreButton = NSButton()

    var folders = [SnippetFolderNode]()
    var snippetStore: SnippetStore { AppEnvironment.current.snippetStore }
    /// 暗号鍵が使えないときは一覧を読めないため、編集もさせない（作ったものが黙って消えるのを防ぐ）
    var isEditable: Bool { AppEnvironment.current.isLibraryUsable }
    /// 右側に出している項目。**入力の保存先は一覧の選択ではなくこちらを見る。**
    /// 一覧の選択が先に変わっても、入力中の文字が別の項目へ入らないようにする
    private(set) var displayedItem: AnyObject?

    var selectedFolder: SnippetFolderNode? {
        guard let item = outlineView.item(atRow: outlineView.selectedRow) else { return nil }
        return outlineView.parent(forItem: item) as? SnippetFolderNode ?? item as? SnippetFolderNode
    }

    private var keyMonitor: Any?
    private lazy var shortcutHintController = ShortcutHintController { [weak self] in self?.shortcutHints ?? [] }

    var shortcutHints: [ShortcutHint] {
        return [ShortcutHint(addButton, "⌘N"), ShortcutHint(deleteButton, "⌘⌫")]
    }

    // MARK: - Initialize
    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 500),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = L10n.snippetEditorTitle
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 600, height: 360)
        window.collectionBehavior = .canJoinAllSpaces
        super.init(window: window)
        window.delegate = self
        buildContent()
        window.center()
        // 画面では編集用のノードを持ち、変更のたびに SnippetStore へ書き戻す
        folders = snippetStore.folders().map(SnippetFolderNode.init)
        outlineView.reloadData()
        folders.forEach { outlineView.expandItem($0) }
        if let folder = folders.first { select(folder) }
        showSelectedItem()
        installKeyMonitor()
        shortcutHintController.onVisibilityChanged = { [weak self] _ in self?.updateHint() }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        window?.makeKeyAndOrderFront(self)
        window?.makeFirstResponder(outlineView)
        shortcutHintController.attach(to: window)
        guard !isEditable else { return }
        NSAlert.showNotice(message: L10n.snippetsUnavailable, informative: L10n.snippetsUnavailableMessage, for: window)
    }

    // MARK: - Keyboard
    private func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, let window = self.window, event.window === window else { return event }
            let editor = window.firstResponder as? NSTextView
            guard let action = SnippetEditorKeyAction.action(
                keyCode: event.keyCode, character: event.charactersIgnoringModifiers?.lowercased(),
                modifiers: event.modifierFlags, isEditingText: editor != nil,
                yieldsKeys: editor?.hasMarkedText() == true || window.isRecordingShortcut) else { return event }
            self.perform(action)
            return nil
        }
    }

    private func perform(_ action: SnippetEditorKeyAction) {
        switch action {
        case .addSnippet: addSnippet()
        case .addFolder:  addFolder()
        case .delete:     deleteSelectedItem()
        case .endEditing: window?.makeFirstResponder(outlineView)
        case .close:      close()
        }
    }

    // MARK: - Add / Delete
    /// 編集できないときは音で知らせる
    private func canEdit() -> Bool {
        if !isEditable { NSSound.beep() }
        return isEditable
    }

    func select(_ item: AnyObject) {
        let row = outlineView.row(forItem: item)
        guard row >= 0 else { return }
        outlineView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        outlineView.scrollRowToVisible(row)
    }

    @objc func addSnippet() {
        guard canEdit() else { return }
        guard let folder = selectedFolder else {
            NSSound.beep()
            return
        }
        window?.makeFirstResponder(outlineView)
        let snippet = SnippetNode(SnippetRecord(index: folder.snippets.count, title: "untitled snippet"))
        folder.snippets.append(snippet)
        snippetStore.saveSnippet(snippet.record, folderID: folder.id)
        outlineView.reloadData()
        outlineView.expandItem(folder)
        select(snippet)
        beginNaming()
    }

    @objc func addFolder() {
        guard canEdit() else { return }
        window?.makeFirstResponder(outlineView)
        let folder = SnippetFolderNode(SnippetFolderRecord(index: snippetStore.nextFolderIndex(), title: "untitled folder"))
        folders.append(folder)
        snippetStore.saveFolder(folder.record)
        outlineView.reloadData()
        select(folder)
        beginNaming()
    }

    /// 足した項目に、そのまま名前を打てるようにする
    private func beginNaming() {
        showSelectedItem()
        window?.makeFirstResponder(titleField)
        titleField.selectText(nil)
    }

    @objc func deleteSelectedItem() {
        guard canEdit() else { return }
        guard let item = outlineView.item(atRow: outlineView.selectedRow) else {
            NSSound.beep()
            return
        }

        let alert = NSAlert()
        alert.messageText = L10n.deleteItem
        alert.informativeText = L10n.areYouSureWantToDeleteThisItem
        alert.addButton(withTitle: L10n.deleteItem)
        alert.addButton(withTitle: L10n.cancel)
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        delete(item)
    }

    func delete(_ item: Any) {
        let row = outlineView.row(forItem: item)
        if let folder = item as? SnippetFolderNode {
            folders.removeAll { $0 === folder }
            snippetStore.deleteFolder(id: folder.id)
            AppEnvironment.current.hotKeyService.unregisterSnippetHotKey(with: folder.id)
        } else if let snippet = item as? SnippetNode,
                  let folder = outlineView.parent(forItem: item) as? SnippetFolderNode,
                  let index = folder.snippets.firstIndex(where: { $0 === snippet }) {
            folder.snippets.remove(at: index)
            snippetStore.deleteSnippet(id: snippet.id)
        }
        outlineView.reloadData()
        // 続けて操作できるよう、近くの項目を選んでおく
        let next = min(row, outlineView.numberOfRows - 1)
        if next >= 0 { outlineView.selectRowIndexes(IndexSet(integer: next), byExtendingSelection: false) }
        showSelectedItem()
    }

    // MARK: - Detail
    /// 一覧で選んでいる項目を右側に出す
    func showSelectedItem() {
        let item = outlineView.item(atRow: outlineView.selectedRow) as AnyObject?
        displayedItem = item
        // 前の項目への入力を、次の項目で取り消せないようにする
        textView.undoManager?.removeAllActions()
        let folder = item as? SnippetFolderNode
        let snippet = item as? SnippetNode
        detailView.isHidden = item == nil
        deleteButton.isEnabled = item != nil
        titleField.stringValue = folder?.title ?? snippet?.title ?? ""
        enableSwitch.state = (folder?.enable ?? snippet?.enable ?? false) ? .on : .off
        textView.string = snippet?.content ?? ""
        textScrollView.isHidden = snippet == nil
        folderCard.isHidden = folder == nil
        folderShortcutRecordView.keyCombo = folder.flatMap { AppEnvironment.current.hotKeyService.snippetKeyCombo(forIdentifier: $0.id) }
        for control in [titleField, enableSwitch] as [NSControl] { control.isEnabled = isEditable }
        textView.isEditable = isEditable
        updateHint()
    }

    private func updateHint() {
        if shortcutHintController.isShowing {
            hintLabel.stringValue = L10n.prefKeysSnippet
        } else if displayedItem is SnippetNode, let folder = selectedFolder {
            hintLabel.stringValue = L10n.snippetShortcutHint(folder.title)
        } else {
            hintLabel.stringValue = ""
        }
    }

    /// 右側に出している項目を保存し、一覧の表示も合わせる
    private func saveDisplayedItem() {
        guard isEditable, let item = displayedItem else { return }
        if let folder = item as? SnippetFolderNode {
            snippetStore.saveFolder(folder.record)
        } else if let snippet = item as? SnippetNode,
                  let folder = folders.first(where: { $0.snippets.contains { $0 === snippet } }) {
            snippetStore.saveSnippet(snippet.record, folderID: folder.id)
        }
        outlineView.reloadItem(item)
    }

    @objc func enableSwitchChanged() {
        let isOn = enableSwitch.state == .on
        (displayedItem as? SnippetFolderNode)?.enable = isOn
        (displayedItem as? SnippetNode)?.enable = isOn
        saveDisplayedItem()
    }

    func rename(to title: String) {
        guard !title.isEmpty else { return }
        (displayedItem as? SnippetFolderNode)?.title = title
        (displayedItem as? SnippetNode)?.title = title
        saveDisplayedItem()
    }

    // MARK: - Save Order
    /// 画面上のフォルダの並びを番号に反映して保存する
    func saveFolderOrder() {
        folders.enumerated().forEach { $0.element.index = $0.offset }
        snippetStore.reorderFolders(folders.map(\.id))
    }

    /// フォルダ内のスニペットの並びを番号に反映して保存する
    func saveSnippetOrder(of folder: SnippetFolderNode) {
        folder.snippets.enumerated().forEach { $0.element.index = $0.offset }
        snippetStore.reorderSnippets(folder.snippets.map(\.id), inFolder: folder.id)
    }
}

// MARK: - NSWindow Delegate
extension CPYSnippetsEditorWindowController: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        // 変換中の文字などを確定させてから閉じる
        window?.makeFirstResponder(outlineView)
        shortcutHintController.detach()
    }
}

// MARK: - NSTextField Delegate（名前）
extension CPYSnippetsEditorWindowController: NSTextFieldDelegate {
    func controlTextDidChange(_ obj: Notification) {
        // 変換中の文字はまだ名前ではない
        guard (titleField.currentEditor() as? NSTextView)?.hasMarkedText() != true else { return }
        rename(to: titleField.stringValue)
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        rename(to: titleField.stringValue)
        // 空の名前は保存せず、元の名前へ戻す
        titleField.stringValue = (displayedItem as? SnippetFolderNode)?.title ?? (displayedItem as? SnippetNode)?.title ?? ""
        updateHint()
    }
}

// MARK: - NSTextView Delegate（本文）
extension CPYSnippetsEditorWindowController: NSTextViewDelegate {
    func textDidChange(_ notification: Notification) {
        guard !textView.hasMarkedText(), let snippet = displayedItem as? SnippetNode else { return }
        snippet.content = textView.string
        saveDisplayedItem()
    }
}

// MARK: - RecordView Delegate
extension CPYSnippetsEditorWindowController: RecordViewDelegate {
    func recordViewShouldBeginRecording(_ recordView: RecordView) -> Bool {
        return displayedItem is SnippetFolderNode
    }

    func recordView(_ recordView: RecordView, canRecordKeyCombo keyCombo: KeyCombo) -> Bool {
        return displayedItem is SnippetFolderNode
    }

    func recordView(_ recordView: RecordView, didChangeKeyCombo keyCombo: KeyCombo?) {
        guard let folder = displayedItem as? SnippetFolderNode else { return }
        guard let keyCombo = keyCombo else {
            AppEnvironment.current.hotKeyService.unregisterSnippetHotKey(with: folder.id)
            return
        }
        AppEnvironment.current.hotKeyService.registerSnippetHotKey(with: folder.id, keyCombo: keyCombo)
    }

    func recordViewDidEndRecording(_ recordView: RecordView) {}
}
