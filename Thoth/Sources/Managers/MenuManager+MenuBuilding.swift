//
//  MenuManager+MenuBuilding.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2018 Clipy Project.
//

import Cocoa
import RxCocoa
import RxSwift

// MARK: - Snippets
extension MenuManager {
    func addSnippetItems(_ menu: NSMenu, separateMenu: Bool) {
        // 暗号鍵が使えないときは一覧が空に見えてしまうため、理由を示す 1 行だけを出す
        guard AppEnvironment.current.isLibraryUsable else {
            if separateMenu { menu.addItem(NSMenuItem.separator()) }
            let item = NSMenuItem(title: L10n.snippetsUnavailable, action: nil)
            item.isEnabled = false
            menu.addItem(item)
            return
        }
        let folderRecords = AppEnvironment.current.snippetStore.folders()
        guard !folderRecords.isEmpty else { return }
        if separateMenu {
            menu.addItem(NSMenuItem.separator())
        }

        // Snippet title
        let labelItem = NSMenuItem(title: L10n.snippet, action: nil)
        labelItem.isEnabled = false
        menu.addItem(labelItem)

        var subMenuIndex = menu.numberOfItems - 1
        let firstIndex = firstIndexOfMenuItems()
        // 表示設定をループ外で一括取得
        let defaults = AppEnvironment.current.defaults
        let isMarkWithNumber = defaults.bool(forKey: Constants.UserDefaults.menuItemsAreMarkedWithNumbers)
        let isShowIcon = defaults.bool(forKey: Constants.UserDefaults.showIconInTheMenu)

        folderRecords
            .filter { $0.enable }
            .forEach { folder in
                let folderTitle = folder.title
                let subMenuItem = makeSubmenuItem(folderTitle)
                menu.addItem(subMenuItem)
                subMenuIndex += 1

                var i = firstIndex
                folder.snippets
                    .filter { $0.enable }
                    .forEach { snippet in
                        let subMenuItem = makeSnippetMenuItem(snippet, listNumber: i, isMarkWithNumber: isMarkWithNumber, isShowIcon: isShowIcon)
                        if let subMenu = menu.item(at: subMenuIndex)?.submenu {
                            subMenu.addItem(subMenuItem)
                            i += 1
                        }
                    }
            }
    }

    func makeSnippetMenuItem(_ snippet: SnippetRecord, listNumber: Int, isMarkWithNumber: Bool, isShowIcon: Bool) -> NSMenuItem {
        let title = trimTitle(snippet.title)
        let titleWithMark = menuItemTitle(title, listNumber: listNumber, isMarkWithNumber: isMarkWithNumber)

        let menuItem = NSMenuItem(title: titleWithMark, action: #selector(AppDelegate.selectSnippetMenuItem(_:)), keyEquivalent: "")
        menuItem.representedObject = snippet.id
        menuItem.toolTip = snippet.content
        menuItem.image = (isShowIcon) ? snippetIcon : nil

        return menuItem
    }
}

// MARK: - Status Item
extension MenuManager {
    func changeStatusItem(_ type: StatusType) {
        removeStatusItem()
        if type == .none { return }

        let image: NSImage?
        switch type {
        case .black:
            image = Asset.statusbarMenuBlack.image
        case .white:
            image = Asset.statusbarMenuWhite.image
        case .none: return
        }
        image?.isTemplate = true

        statusItem = NSStatusBar.system.statusItem(withLength: -1)
        statusItem?.button?.image = image
        // 旧 highlightMode = true と同じ（押下中にボタンを反転表示する）
        (statusItem?.button?.cell as? NSButtonCell)?.highlightsBy = [.pushInCellMask, .changeBackgroundCellMask]
        statusItem?.button?.toolTip = "\(Constants.Application.name) v\(Bundle.main.appVersion ?? "")"
        // クリック時も検索ボックス一体型パネルを表示する（NSMenu は割り当てない）
        statusItem?.button?.target = self
        statusItem?.button?.action = #selector(statusItemClicked)
    }

    /// ステータスバーアイコンのクリックで検索ボックス一体型パネルを表示する。
    /// 表示中の再クリックはトグルとして閉じる
    @objc func statusItemClicked() {
        if let panel = historyPickerPanel, panel.isVisible {
            dismissHistoryPicker()
            return
        }
        popUpHistorySearchPanel()
    }

    fileprivate func removeStatusItem() {
        if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }
}

// MARK: - Settings
extension MenuManager {
    func firstIndexOfMenuItems() -> NSInteger {
        return AppEnvironment.current.defaults.bool(forKey: Constants.UserDefaults.menuItemsTitleStartWithZero) ? 0 : 1
    }
}

// MARK: - NSMenuDelegate (StatusBar クリックからのメニュー表示用)
extension MenuManager: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        // popUpMenu() を経由しない表示経路でも、表示直前に最新の内容へ再構築する
        if menu === snippetMenu {
            rebuildMenuIfNeeded(.snippet)
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        openMenuCount += 1
        menuKeyTap.open()
    }

    func menuDidClose(_ menu: NSMenu) {
        openMenuCount = max(0, openMenuCount - 1)
        if openMenuCount == 0 { menuKeyTap.close() }
    }

    /// popUp() から戻った（メニューがすべて閉じた）ときに呼ぶ。
    /// 閉じた通知を取りこぼしても、キー入力を受け取ったままにしない
    func menuTrackingDidEnd() {
        openMenuCount = 0
        menuKeyTap.close()
    }
}
