//
//  CPYSecureInfoSplitViewController+Keyboard.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

// MARK: - Keyboard Handling
//
// セキュア情報確認ウィンドウのキー操作。
// 「キー入力 → 操作」の写像を純粋関数 keyAction(...) に切り出し、
// ハンドラはその結果を実行するだけにしている（割り当ての仕様をテストで固定できる）。
//
// ローカルイベントモニターは Split VC が 1 つだけ持つ。左右のペインそれぞれに
// 登録すると、アプリ全体を監視するモニターが増えて他ウィンドウと干渉するため。
extension CPYSecureInfoSplitViewController {

    func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, event.window === self.view.window else { return event }
            return self.handleKeyDown(event) ? nil : event
        }
    }

    /// - Returns: イベントを消費した場合 true
    private func handleKeyDown(_ event: NSEvent) -> Bool {
        // テキスト入力中（検索欄・値の編集など）は文字入力を優先する。
        // NSTextField はフォーカスを受けた時点でフィールドエディタ（NSTextView）が
        // first responder になるため、これで「入力欄にいるか」を判定できる
        let isEditingText = view.window?.firstResponder is NSTextView
        guard let action = Self.keyAction(keyCode: event.keyCode,
                                          character: event.charactersIgnoringModifiers?.lowercased(),
                                          modifiers: event.modifierFlags,
                                          isEditingText: isEditingText) else { return false }
        perform(action)
        return true
    }

    /// キー入力から実行するアクションを決める（純粋関数のためユニットテスト可能）。
    ///
    /// - ⌘ 付きのショートカットはキーボード配列に依存しないよう文字で判定する
    /// - vim 風のキー（h/j/k/l）は本アプリの他の画面と同じくキーコードで判定する
    /// - **Esc は 2 段階**: 入力中なら編集の確定、そうでなければウィンドウを閉じる
    /// - 入力中は h/j/k/l と `/` を効かせない（文字として打てなくなるため）
    static func keyAction(keyCode: UInt16, character: String?,
                          modifiers: NSEvent.ModifierFlags, isEditingText: Bool) -> SecureInfoKeyAction? {
        let flags = modifiers.intersection(.deviceIndependentFlagsMask)

        // ⌘⇧Z（やり直し）。charactersIgnoringModifiers は Shift だけは無視しないため
        // "Z" が届く。呼び出し側で小文字化済みなので "z" で判定できる
        if flags == [.command, .shift] {
            switch character {
            case "z": return isEditingText ? nil : .redo
            case "n": return .addField
            case "a": return .attachFile
            default:  return nil
            }
        }

        if flags == .command {
            switch character {
            case "f": return .focusSearch
            case "s": return .save
            case "n": return .addItem
            case "w": return .close
            case ",": return .openSettings
            // 入力中でも効かせる。パスワード欄を編集している最中こそ使いたい操作で、
            // ⌘G は AppKit の標準編集操作と衝突しない
            case "g": return .generatePassword
            // ⌘Z は入力中だと打鍵の取り消し（AppKit 標準）。横取りすると
            // 打ちかけの文字を戻せなくなるうえ、確定済みの変更まで巻き戻る
            case "z": return isEditingText ? nil : .undo
            case "y": return .toggleReveal
            // 入力中でも効かせる。⌘ と数字の組み合わせは標準の編集操作に無い
            case let digit? where ("1"..."9").contains(digit) && digit.count == 1:
                return Int(digit).map { .copyField(number: $0) }
            default:
                // ⌘Delete はテキスト入力中だと「行頭まで削除」の標準操作。
                // 横取りするとアイテムごと消えてしまうため、入力中は割り当てない
                return (keyCode == KeyCode.delete && !isEditingText) ? .deleteItem : nil
            }
        }

        if flags == .control {
            switch keyCode {
            case KeyCode.letterJ: return .reorderDown
            case KeyCode.letterK: return .reorderUp
            default: return nil
            }
        }

        guard flags.isEmpty else { return nil }

        if keyCode == KeyCode.escape {
            return isEditingText ? .endEditing : .close
        }
        guard !isEditingText else { return nil }

        switch keyCode {
        case KeyCode.letterJ:                              return .moveSelectionDown
        case KeyCode.letterK:                              return .moveSelectionUp
        case KeyCode.letterL, KeyCode.rightArrow, KeyCode.returnKey: return .focusDetail
        case KeyCode.letterH, KeyCode.leftArrow:           return .focusList
        case KeyCode.slash:                          return .focusSearch
        default:                                     return nil
        }
    }

    private func perform(_ action: SecureInfoKeyAction) {
        switch action {
        case .focusSearch:
            listViewController.focusSearchField()
        case .focusList:
            listViewController.focusList()
        case .focusDetail:
            detailViewController.focusTitleField()
        case .moveSelectionDown:
            listViewController.moveSelection(by: 1)
        case .moveSelectionUp:
            listViewController.moveSelection(by: -1)
        case .reorderDown:
            reorder(by: 1)
        case .reorderUp:
            reorder(by: -1)
        case .addItem:
            addItem()
        case .deleteItem:
            confirmDeleteSelectedItem()
        case .save:
            // 編集中のテキストを確定させてから保存する
            view.window?.makeFirstResponder(nil)
            hasShownCommitFailure = false
            commitIfNeeded()
        case .generatePassword:
            presentPasswordGenerator()
        case .addField:
            detailViewController.openAddFieldMenu()
        case .attachFile:
            presentAttachPanel()
        case .openSettings:
            presentSettings()
        case .copyField(let number):
            detailViewController.copyRow(number: number)
        case .toggleReveal:
            detailViewController.toggleRevealByShortcut()
        case .undo:
            performUndo()
        case .redo:
            performRedo()
        case .endEditing:
            view.window?.makeFirstResponder(nil)
            commitIfNeeded()
        case .close:
            view.window?.performClose(nil)
        }
    }

    /// 右ペインに編集中の行があればフィールドを、無ければ一覧のアイテムを動かす
    private func reorder(by offset: Int) {
        if detailViewController.focusedRow != nil {
            moveFocusedField(by: offset)
        } else {
            moveSelectedItem(by: offset)
        }
    }
}

// MARK: - Move

extension CPYSecureInfoSplitViewController {

    /// フォーカスのあるフィールド行を上下に動かす（Ctrl+j / Ctrl+k）
    func moveFocusedField(by offset: Int) {
        guard let row = detailViewController.focusedRow else { NSSound.beep(); return }
        guard let index = detailViewController.fieldRows.firstIndex(where: { $0 === row }) else { return }
        moveField(fieldID: row.field.fieldID, toIndex: index + offset)
    }

    /// 選択中アイテムを一覧内で上下に動かす（Ctrl+j / Ctrl+k）。
    /// 絞り込み中は見えている順と保存順が一致しないため行わない
    func moveSelectedItem(by offset: Int) {
        guard let item = editor.selectedItem,
              let index = editor.items.firstIndex(where: { $0.itemID == item.itemID }) else {
            NSSound.beep()
            return
        }
        reorderItem(itemID: item.itemID, toIndex: index + offset)
    }
}
