import Quick
import Nimble
import AppKit
@testable import Thoth

// MARK: - Secure Info Window Action Menu / Close Button Tests
//
// アイテム全域にわたる操作（取り消し・やり直し・入出力）の置き場と、
// ウィンドウを閉じる導線。
//
// 削除ボタンがホバーでしか出ないぶん、「戻せる」ことは目に見えている必要がある。
// ⚙ メニューに取り消しを置くのはそのため。

class SecureInfoActionMenuSpec: QuickSpec {

    private typealias ListVC = CPYSecureInfoListViewController

    override class func spec() {
        menuTitleSpecs()
        menuStructureSpecs()
        menuActionSpecs()
        readOnlySpecs()
        bottomBarSpecs()
    }

    // MARK: - Titles

    private static func menuTitleSpecs() {
        describe("取り消し項目の表示名") {

            it("何が戻るのかを名前に出す") {
                expect(ListVC.undoTitle(for: .deleteItem)) == L10n.secureInfoUndoFormat(L10n.secureInfoActionDelete)
                expect(ListVC.redoTitle(for: .importItems)) == L10n.secureInfoRedoFormat(L10n.secureInfoActionImport)
            }

            it("戻せるものが無ければ操作名を空にする") {
                expect(ListVC.undoTitle(for: nil)) == L10n.secureInfoUndoFormat("")
                expect(ListVC.redoTitle(for: nil)) == L10n.secureInfoRedoFormat("")
            }

            it("すべての操作に名前がある") {
                let actions: [SecureInfoUndoAction] = [.edit, .addItem, .deleteItem, .reorderItems, .importItems]
                for action in actions {
                    expect(action.localizedName).toNot(beEmpty())
                }
                // 取り違えが起きないよう、名前は互いに異なること
                expect(Set(actions.map { $0.localizedName }).count) == actions.count
            }
        }
    }

    // MARK: - Structure

    private static func menuStructureSpecs() {
        describe("⚙ メニューの構成") {

            func makeListViewController(canUndo: Bool = false, canRedo: Bool = false,
                                        isReadOnly: Bool = false) -> ListVC {
                let editor = SecureInfoEditor()
                editor.setItems([SecureMenuItem(itemID: "s1", title: "GitHub")])
                editor.isReadOnly = isReadOnly
                let listViewController = ListVC(editor: editor)
                _ = listViewController.view
                listViewController.undoState = {
                    (undo: canUndo ? .deleteItem : nil, redo: canRedo ? .edit : nil)
                }
                return listViewController
            }

            it("取り消し・やり直し・インポート・エクスポートが並ぶ") {
                let menu = makeListViewController().makeActionMenu()
                let titles = menu.items.map { $0.isSeparatorItem ? "-" : $0.title }
                expect(titles) == [ListVC.undoTitle(for: nil), ListVC.redoTitle(for: nil), "-",
                                   L10n.importSecureItems, L10n.exportSecureItems, "-", L10n.vaultMenu]
            }

            it("⌘Z / ⌘⇧Z を項目に表示する") {
                let menu = makeListViewController().makeActionMenu()
                expect(menu.items[0].keyEquivalent) == "z"
                expect(menu.items[1].keyEquivalent.lowercased()) == "z"
                expect(menu.items[1].keyEquivalentModifierMask.contains(.shift)) == true
            }

            // 押しても何も起きない項目を有効に見せない。
            // autoenablesItems に任せると、validateMenuItem 未実装で全部有効になる
            it("戻せるものが無ければ取り消しを無効にする") {
                let menu = makeListViewController(canUndo: false, canRedo: false).makeActionMenu()
                expect(menu.autoenablesItems) == false
                expect(menu.items[0].isEnabled) == false
                expect(menu.items[1].isEnabled) == false
            }

            it("戻せるものがあれば有効にし、名前も出す") {
                let menu = makeListViewController(canUndo: true, canRedo: true).makeActionMenu()
                expect(menu.items[0].isEnabled) == true
                expect(menu.items[0].title) == ListVC.undoTitle(for: .deleteItem)
                expect(menu.items[1].isEnabled) == true
                expect(menu.items[1].title) == ListVC.redoTitle(for: .edit)
            }
        }
    }

    // MARK: - Actions

    private static func menuActionSpecs() {
        describe("⚙ メニューの通知") {

            it("各項目がそれぞれの要求を通知する") {
                let editor = SecureInfoEditor()
                editor.setItems([SecureMenuItem(itemID: "s1", title: "GitHub")])
                let listViewController = ListVC(editor: editor)
                _ = listViewController.view
                listViewController.undoState = { (undo: .edit, redo: .edit) }

                var fired: [String] = []
                listViewController.onUndoRequested = { fired.append("undo") }
                listViewController.onRedoRequested = { fired.append("redo") }
                listViewController.onImportRequested = { fired.append("import") }
                listViewController.onExportRequested = { fired.append("export") }
                listViewController.onVaultRequested = { fired.append("vault") }

                for item in listViewController.makeActionMenu().items where !item.isSeparatorItem {
                    _ = item.target?.perform(item.action, with: item)
                }
                expect(fired) == ["undo", "redo", "import", "export", "vault"]
            }
        }
    }

    // MARK: - Read only

    /// キーチェーンを読み出せない状態。取り込みは保存が拒否されるだけだが、
    /// **書き出しは 0 件の JSON を作ってしまい、既存のバックアップを空で上書きしうる**
    private static func readOnlySpecs() {
        describe("読み取り専用のとき") {

            it("インポートとエクスポートを無効にする") {
                let editor = SecureInfoEditor()
                editor.isReadOnly = true
                let listViewController = ListVC(editor: editor)
                _ = listViewController.view
                let menu = listViewController.makeActionMenu()
                expect(menu.items[3].isEnabled) == false
                expect(menu.items[4].isEnabled) == false
            }

            it("Split VC 側でも入出力を受け付けない") {
                let splitViewController = CPYSecureInfoSplitViewController()
                _ = splitViewController.view
                splitViewController.editor.isReadOnly = false
                expect(splitViewController.allowsTransfer) == true
                splitViewController.editor.isReadOnly = true
                expect(splitViewController.allowsTransfer) == false
            }
        }
    }

    // MARK: - Bottom bar

    private static func bottomBarSpecs() {
        describe("右ペイン下端の操作") {

            func makeDetail() -> CPYSecureInfoDetailViewController {
                let detailViewController = CPYSecureInfoDetailViewController()
                _ = detailViewController.view
                return detailViewController
            }

            it("追加メニューに、すべての種別とワンタイムパスワードが並ぶ") {
                let titles = makeDetail().addFieldButton.menu?.items.map { $0.isSeparatorItem ? "-" : $0.title }
                expect(titles) == [L10n.secureInfoAddField]
                    + SecureInfoFieldTemplate.allCases.map { $0.menuTitle } + ["-", L10n.addTOTP]
            }

            it("ワンタイムパスワードの項目で取り込みを要求する") {
                let detail = makeDetail()
                var requested = 0
                detail.onAddTOTPRequested = { requested += 1 }
                guard let item = detail.addFieldButton.menu?.items.last else { return fail("no item") }
                _ = item.target?.perform(item.action, with: item)
                expect(requested) == 1
            }

            it("選択が無ければ追加系のボタンと案内を隠す") {
                let detail = makeDetail()
                detail.show(item: nil)
                expect(detail.addFieldButton.isHidden) == true
                expect(detail.generatePasswordButton.isHidden) == true
                expect(detail.guideLabel.isHidden) == true
                detail.show(item: SecureMenuItem(title: "A"))
                expect(detail.guideLabel.isHidden) == false
            }

            it("⌘ を押している間だけ、案内がキーの説明に変わる") {
                let detail = makeDetail()
                expect(detail.guideLabel.stringValue) == L10n.secureInfoAutosaved
                detail.updateGuide(showsKeys: true)
                expect(detail.guideLabel.stringValue) == L10n.secureInfoKeyGuide
                detail.updateGuide(showsKeys: false)
                expect(detail.guideLabel.stringValue) == L10n.secureInfoAutosaved
            }
        }
    }
}
