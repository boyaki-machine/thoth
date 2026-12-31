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
// 上部に取り消しを置くのはそのため。

class SecureInfoActionMenuSpec: QuickSpec {

    private typealias Bar = SecureInfoToolbar

    override class func spec() {
        menuTitleSpecs()
        toolbarSpecs()
        readOnlySpecs()
        bottomBarSpecs()
    }

    // MARK: - Titles

    private static func menuTitleSpecs() {
        describe("取り消し項目の表示名") {

            it("何が戻るのかを名前に出す") {
                expect(Bar.undoTitle(for: .deleteItem)) == L10n.secureInfoUndoFormat(L10n.secureInfoActionDelete)
                expect(Bar.redoTitle(for: .importItems)) == L10n.secureInfoRedoFormat(L10n.secureInfoActionImport)
            }

            it("戻せるものが無ければ操作名を空にする") {
                expect(Bar.undoTitle(for: nil)) == L10n.secureInfoUndoFormat("")
                expect(Bar.redoTitle(for: nil)) == L10n.secureInfoRedoFormat("")
            }

            it("すべての操作に名前がある") {
                let actions: [SecureInfoUndoAction] = [.edit, .addItem, .deleteItem, .reorderItems, .importItems, .attach]
                for action in actions {
                    expect(action.localizedName).toNot(beEmpty())
                }
                // 取り違えが起きないよう、名前は互いに異なること
                expect(Set(actions.map { $0.localizedName }).count) == actions.count
            }
        }
    }

    // MARK: - Structure

    private static func toolbarSpecs() {
        describe("上部の操作") {

            it("戻せるものが無ければ取り消しを無効にし、あれば何が戻るのかを示す") {
                let toolbar = SecureInfoToolbar()
                expect([toolbar.undoButton.isEnabled, toolbar.redoButton.isEnabled]) == [false, false]
                toolbar.update(undo: .deleteItem, redo: .edit, isReadOnly: false)
                expect([toolbar.undoButton.isEnabled, toolbar.redoButton.isEnabled]) == [true, true]
                expect(toolbar.undoButton.toolTip).to(contain(L10n.secureInfoActionDelete))
            }

            it("☰ メニューに、設定・読み込み・書き出しが並ぶ") {
                let titles = SecureInfoToolbar().menuButton.menu?.items.dropFirst().map { $0.isSeparatorItem ? "-" : $0.title }
                expect(titles) == [L10n.secureInfoToolbarSettings, "-", L10n.importSecureItems, L10n.exportSecureItems]
            }

            it("それぞれの操作を通知する") {
                let toolbar = SecureInfoToolbar()
                var fired: [String] = []
                toolbar.onUndo = { fired.append("undo") }
                toolbar.onRedo = { fired.append("redo") }
                toolbar.onSettings = { fired.append("settings") }
                toolbar.onImport = { fired.append("import") }
                toolbar.onExport = { fired.append("export") }
                toolbar.update(undo: .edit, redo: .edit, isReadOnly: false)
                [toolbar.undoButton, toolbar.redoButton].forEach { $0.performClick(nil) }
                for item in toolbar.menuButton.menu?.items.dropFirst() ?? [] where !item.isSeparatorItem {
                    _ = item.target?.perform(item.action, with: item)
                }
                expect(fired) == ["undo", "redo", "settings", "import", "export"]
            }

            it("すべての操作がツールバーに並ぶ") {
                let toolbar = SecureInfoToolbar()
                let bar = toolbar.makeToolbar()
                let views = toolbar.toolbarDefaultItemIdentifiers(bar).compactMap {
                    toolbar.toolbar(bar, itemForItemIdentifier: $0, willBeInsertedIntoToolbar: true)?.view
                }
                expect(views) == [toolbar.undoButton, toolbar.redoButton, toolbar.menuButton]
            }
        }
    }

    // MARK: - Read only

    /// キーチェーンを読み出せない状態。取り込みは保存が拒否されるだけだが、
    /// **書き出しは 0 件の JSON を作ってしまい、既存のバックアップを空で上書きしうる**
    private static func readOnlySpecs() {
        describe("読み取り専用のとき") {

            it("追加・削除と ☰ メニューを無効にする") {
                let toolbar = SecureInfoToolbar()
                toolbar.update(undo: nil, redo: nil, isReadOnly: true)
                expect(toolbar.menuButton.isEnabled) == false
                let editor = SecureInfoEditor()
                editor.setItems([SecureMenuItem(title: "A")])
                let list = CPYSecureInfoListViewController(editor: editor)
                _ = list.view
                list.reload()
                expect([list.addButton.isEnabled, list.removeButton.isEnabled]) == [true, true]
                editor.isReadOnly = true
                list.reload()
                expect([list.addButton.isEnabled, list.removeButton.isEnabled]) == [false, false]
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
                    + SecureInfoFieldTemplate.allCases.flatMap { $0 == .note ? ["-", $0.menuTitle] : [$0.menuTitle] } + ["-", L10n.addTOTP]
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
