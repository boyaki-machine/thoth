//
//  CPYHistoryPickerPanel+TableView.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2018 Clipy Project.
//

import Cocoa

// MARK: - Sub-Panel

extension CPYHistoryPickerPanel {
    /// 選択中の行がグループなら右側サブパネルにそのクリップ一覧を表示する
    func updateSubPanel() {
        guard isVisible else { return }
        let idx = tableView.selectedRow
        guard idx >= 0, idx < rows.count, case .group(let group) = rows[idx],
              !group.clips.isEmpty else {
            closeSubPanel()
            return
        }
        openSubPanel(for: group, atRow: idx)
    }

    func openSubPanel(for group: ClipGroup, atRow rowIndex: Int) {
        let rowRectInTable  = tableView.rect(ofRow: rowIndex)
        let rowRectInWindow = tableView.convert(rowRectInTable, to: nil)
        let rowRectInScreen = convertToScreen(rowRectInWindow)

        let sub: CPYHistorySubPanel
        if let existing = subPanel {
            sub = existing
        } else {
            sub = CPYHistorySubPanel()
            sub.onClipClicked = { [weak self] clipIndex in
                self?.confirmSubClip(at: clipIndex)
            }
            // ホバーでクリップが選択されたら、Enter で確定できるようサブパネルモードへ移る
            sub.onClipHovered = { [weak self] _ in
                self?.isInSubPanelMode = true
            }
            subPanel = sub
            addChildWindow(sub, ordered: .above)
        }

        sub.setEntries(makeSubEntries(for: group))

        let placement = PickerPanelSupport.subPanelPlacement(mainFrame: frame, subPanelSize: sub.frame.size,
                                                             rowTopY: rowRectInScreen.maxY,
                                                             visible: PickerPanelSupport.visibleFrame(intersecting: frame))
        subPanelOnLeft = placement.isOnLeft
        sub.setFrameOrigin(placement.origin)
        sub.orderFront(nil)
    }

    func closeSubPanel() {
        guard let sub = subPanel else { return }
        removeChildWindow(sub)
        sub.close()
        subPanel = nil
        isInSubPanelMode = false
        subPanelOnLeft = false
    }

    /// サブパネルへキーボード操作の対象を移す（→ / l / Enter）
    func enterSubPanel() {
        guard let sub = subPanel, !sub.currentClips.isEmpty else { return }
        isInSubPanelMode = true
        sub.selectFirst()
    }

    /// サブパネル内の指定クリップを確定する（クリック・Enter の両方から呼ばれる）
    func confirmSubClip(at clipIndex: Int) {
        guard let sub = subPanel,
              clipIndex >= 0, clipIndex < sub.currentClips.count else { return }
        onSelect?(sub.currentClips[clipIndex].dataHash)
    }

    /// メニュータブの設定を反映したサブパネル表示行を組み立てる
    func makeSubEntries(for group: ClipGroup) -> [CPYHistorySubPanel.Entry] {
        return group.clips.map { clip in
            // グループ内番号 = 元の位置のグループ内オフセット + 番号開始値
            let number = clip.index - group.startIndex + settings.numberOffset
            let thumbnailVisible = clip.hasThumbnail
                && ((clip.isColorCode && settings.showColorCode)
                    || (!clip.isColorCode && settings.showImage))
            let toolTip: String? = settings.showToolTip && !clip.fullTitle.isEmpty
                ? String(clip.fullTitle.prefix(settings.maxToolTipLength))
                : nil
            return CPYHistorySubPanel.Entry(clip: clip,
                                            number: number,
                                            title: settings.rowTitle(clip.title, number: number),
                                            accessory: settings.rowAccessory(number: number),
                                            toolTip: toolTip,
                                            showsThumbnail: thumbnailVisible,
                                            showsTypeIcon: settings.showIcon)
        }
    }
}

// MARK: - NSTableViewDataSource

extension CPYHistoryPickerPanel: NSTableViewDataSource {
    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
}

// MARK: - NSTableViewDelegate

extension CPYHistoryPickerPanel: NSTableViewDelegate {

    func tableView(_ tableView: NSTableView,
                   viewFor tableColumn: NSTableColumn?,
                   row: Int) -> NSView? {
        switch rows[row] {
        case let .sectionHeader(title, shortcut):
            let cell = (tableView.makeView(withIdentifier: CellID.header, owner: nil) as? PickerHeaderCell)
                       ?? PickerHeaderCell(identifier: CellID.header)
            cell.textField?.stringValue = title
            cell.shortcutLabel.stringValue = shortcut ?? ""
            return cell

        case .clip(let item):
            let cell = rowCell(CellID.clip)
            let number = item.index + settings.numberOffset
            cell.configure(title: settings.rowTitle(item.title, number: number),
                           icon: settings.showIcon ? CPYHistorySubPanel.typeIcon(for: item) : nil,
                           accessory: settings.rowAccessory(number: number))
            cell.toolTip = settings.showToolTip && !item.fullTitle.isEmpty
                ? String(item.fullTitle.prefix(settings.maxToolTipLength))
                : nil
            return cell

        case .group(let group):
            let cell = rowCell(CellID.group)
            cell.configure(title: group.title, icon: icon("folder"), accessory: .disclosure)
            return cell

        case .separator:
            return tableView.makeView(withIdentifier: CellID.sep, owner: nil)
                ?? PickerPanelSupport.makeSeparatorView(identifier: CellID.sep)

        case .action(let action):
            let cell = rowCell(CellID.action)
            cell.configure(title: action.name, icon: icon(action.symbolName), accessory: action.accessory)
            return cell

        case .noResults:
            let cell = (tableView.makeView(withIdentifier: CellID.info, owner: nil) as? NSTableCellView)
                       ?? PickerPanelSupport.makeTextCell(identifier: CellID.info, indent: PickerRowCell.Layout.sidePadding)
            cell.textField?.stringValue = L10n.secureMenuNoResults
            cell.textField?.textColor   = .secondaryLabelColor
            return cell
        }
    }

    private func rowCell(_ identifier: NSUserInterfaceItemIdentifier) -> PickerRowCell {
        return (tableView.makeView(withIdentifier: identifier, owner: nil) as? PickerRowCell)
            ?? PickerRowCell(identifier: identifier)
    }

    /// 「種類のアイコンを表示」がオフのときは、行のアイコンもすべて出さない
    private func icon(_ symbolName: String) -> NSImage? {
        guard settings.showIcon else { return nil }
        return NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        return PickerRowView()
    }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        switch rows[row] {
        case .separator:     return Layout.sepRowH
        case .sectionHeader: return Layout.headerRowH
        default:             return Layout.rowH
        }
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        rows[row].isSelectable
    }
}

// MARK: - NSSearchFieldDelegate

extension CPYHistoryPickerPanel: NSSearchFieldDelegate {
    func controlTextDidChange(_ obj: Notification) {
        guard (obj.object as? NSSearchField) === searchField else { return }
        startIndexingIfNeeded()
        rebuildRows()
    }
}

// MARK: - Keyboard

extension CPYHistoryPickerPanel {
    /// keyDown イベントを処理する。処理した場合は true を返し、
    /// false の場合は呼び出し元（`sendEvent`）が super へ委譲する。
    ///
    /// セキュアアイテムパネルと同じ 2 モード制:
    /// - 通常モード: グループ行・固定行を移動。→ / l / Enter でサブパネルへ
    /// - サブパネルモード: グループ内クリップを移動。端で隣のグループへロールオーバー
    ///
    /// 検索欄フォーカス中（searching）でも ↓↑ と Enter はリスト操作として扱う。
    /// ただし IME 変換中（composing）は候補ウィンドウの操作を奪わないよう素通しする
    /// （変換確定の Enter・候補移動の ↓↑ を横取りしない）
    func handleKeyDown(_ event: NSEvent) -> Bool {
        let searching = searchField.currentEditor() != nil
        let composing = (searchField.currentEditor() as? NSTextView)?.hasMarkedText() == true

        // 旧メニューのショートカットとの互換: 非検索時の単キー・数字キー
        if !searching, let chars = event.charactersIgnoringModifiers?.lowercased(),
           event.modifierFlags.isDisjoint(with: [.command, .option, .control]) {
            // 固定セクションを出していないとき（コピー履歴ウィンドウ）は
            // 対応する行が無いのでツール系のショートカットも効かせない
            if showsFixedSections,
               let action = PanelAction.allCases.first(where: { $0.shortcutKey == chars }) {
                onAction?(action)
                return true
            }
            // 「数字キーショートカットを付ける」設定が有効な場合のみ
            if case "0"..."9" = chars, settings.numericKeysEnabled, let number = Int(chars) {
                confirmClip(withDigit: number)
                return true
            }
        }

        if isInSubPanelMode {
            return handleSubPanelModeKey(event, searching: searching, composing: composing)
        }
        return handleNormalModeKey(event, searching: searching, composing: composing)
    }

    /// 通常モード（グループ行・固定行の移動）のキー処理
    private func handleNormalModeKey(_ event: NSEvent, searching: Bool, composing: Bool) -> Bool {
        switch Int(event.keyCode) {
        case 125:                       // ↓
            if composing { return false }
            selectNext()
            return true
        case 126:                       // ↑
            if composing { return false }
            selectPrev()
            return true
        case 38 where !searching:       // j
            selectNext()
            return true
        case 40 where !searching:       // k
            selectPrev()
            return true
        // → / l と ← / h はサブパネルの位置に合わせて意味を入れ替える:
        // サブが右側なら → でサブへ・← で閉じる、左側なら ← でサブへ・→ で閉じる
        // （検索入力中はカーソル移動を妨げないようガードする）
        case 124 where !searching, 37 where !searching:  // → / l
            if subPanelOnLeft { close() } else { enterSubPanel() }
            return true
        case 123 where !searching, 4 where !searching:  // ← / h
            if subPanelOnLeft { enterSubPanel() } else { close() }
            return true
        case 36, 76:                    // Enter / Numpad Enter
            if searching && composing { return false }
            confirmSelection()
            return true
        case 53:                        // Esc（サブ解除 → クエリ消去 → リストへ → クローズの段階制）
            handleEsc()
            return true
        case 44 where !searching:       // / → 検索ボックスにフォーカス
            makeFirstResponder(searchField)
            return true
        default:
            return false
        }
    }

    /// サブパネルモード（グループ内クリップの移動・確定）のキー処理。
    /// 端に達したら隣のグループへロールオーバーする（セキュアパネルと同じ）
    private func handleSubPanelModeKey(_ event: NSEvent, searching: Bool, composing: Bool) -> Bool {
        // ↓↑ は検索入力中も効かせ、j / k は検索入力中は文字入力に譲る（通常モードと同じ）
        switch Int(event.keyCode) {
        case 125:                       // ↓
            if composing { return false }
            selectNextSubClip()
            return true
        case 38 where !searching:       // j
            selectNextSubClip()
            return true
        case 126:                       // ↑
            if composing { return false }
            selectPrevSubClip()
            return true
        case 40 where !searching:       // k
            selectPrevSubClip()
            return true
        case 36, 76:                    // Enter / Numpad Enter
            if searching && composing { return false }
            if let sub = subPanel { confirmSubClip(at: sub.selectedClipIndex) }
            return true
        // → / l と ← / h はサブパネルの位置に合わせて意味を入れ替える:
        // サブが右側なら → で確定・← でグループ列へ戻る、左側ならその逆
        // （検索入力中はカーソル移動を妨げないようガードする）
        case 124 where !searching, 37 where !searching:  // → / l
            if subPanelOnLeft {
                isInSubPanelMode = false
                subPanel?.deselect()
            } else if let sub = subPanel {
                confirmSubClip(at: sub.selectedClipIndex)
            }
            return true
        case 123 where !searching, 4 where !searching:  // ← / h
            if subPanelOnLeft {
                if let sub = subPanel { confirmSubClip(at: sub.selectedClipIndex) }
            } else {
                isInSubPanelMode = false
                subPanel?.deselect()
            }
            return true
        case 53:                        // Esc
            handleEsc()
            return true
        case 44 where !searching:       // / → 検索ボックスにフォーカス
            makeFirstResponder(searchField)
            return true
        default:
            return false
        }
    }

    /// サブパネル内で次のクリップへ移動する。末尾なら次のグループへロールオーバーする
    private func selectNextSubClip() {
        guard !(subPanel?.selectNext() ?? false) else { return }
        isInSubPanelMode = false
        selectNextGroupOnly()
        if subPanel != nil { isInSubPanelMode = true; subPanel?.selectFirst() }
    }

    /// サブパネル内で前のクリップへ移動する。先頭なら前のグループへロールオーバーする
    private func selectPrevSubClip() {
        guard !(subPanel?.selectPrev() ?? false) else { return }
        isInSubPanelMode = false
        selectPrevGroupOnly()
        if subPanel != nil { isInSubPanelMode = true; subPanel?.selectLast() }
    }

    /// グループ行のみを対象に次の行へ移動する（固定行へは進まない。ロールオーバー用）
    private func selectNextGroupOnly() {
        let current = tableView.selectedRow
        var nextIdx = current + 1
        while nextIdx < rows.count {
            if case .group = rows[nextIdx] { break }
            nextIdx += 1
        }
        guard nextIdx < rows.count, case .group = rows[nextIdx] else { return }
        tableView.selectRowIndexes(IndexSet(integer: nextIdx), byExtendingSelection: false)
        tableView.scrollRowToVisible(nextIdx)
        updateSubPanel()
    }

    /// グループ行のみを対象に前の行へ移動する（ロールオーバー用）
    private func selectPrevGroupOnly() {
        let current = tableView.selectedRow
        var prevIdx = current - 1
        while prevIdx >= 0 {
            if case .group = rows[prevIdx] { break }
            prevIdx -= 1
        }
        guard prevIdx >= 0, case .group = rows[prevIdx] else { return }
        tableView.selectRowIndexes(IndexSet(integer: prevIdx), byExtendingSelection: false)
        tableView.scrollRowToVisible(prevIdx)
        updateSubPanel()
    }
}

// MARK: - Click

extension CPYHistoryPickerPanel {
    @objc func rowClicked() {
        let clicked = tableView.clickedRow
        guard clicked >= 0, clicked < rows.count else { return }
        switch rows[clicked] {
        case .group:
            // グループはクリックで選択し、サブパネルを表示する（確定はサブパネル側で）
            tableView.selectRowIndexes(IndexSet(integer: clicked), byExtendingSelection: false)
            isInSubPanelMode = false
            updateSubPanel()
        case .clip, .action:
            tableView.selectRowIndexes(IndexSet(integer: clicked), byExtendingSelection: false)
            confirmSelection()
        default:
            break
        }
    }
}
