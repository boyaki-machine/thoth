//
//  SnippetEditorSpec.swift
//
//  ThothTests
//

import AppKit
import Quick
import Nimble
@testable import Thoth

/// スニペット編集の画面。入力がどこへ保存されるかを、実際の画面と保存層で確かめる
class SnippetEditorSpec: QuickSpec {

    override class func spec() {
        keySpecs()
        editingSpecs()
        listSpecs()
        exportSpecs()
    }

    // MARK: - Export

    private static func exportSpecs() {
        describe("スニペットの書き出し") {
            func export(_ content: String) -> (xml: String, hasRemovedCharacters: Bool) {
                return Editor.exportedXML(of: [SnippetFolderRecord(id: "f", index: 0, title: "a", snippets: [
                    SnippetRecord(id: "s", index: 0, title: "b", content: content)
                ])])
            }

            it("XML に書けない制御文字がある → 除いて知らせ、読み込める形で書き出す") {
                let result = export("色\u{1b}[31m\u{0}<&>\t\n😀")
                expect(result.hasRemovedCharacters) == true
                let parsed = try? XMLDocument(xmlString: result.xml)
                expect(parsed?.rootElement()?.stringValue).to(contain("色[31m<&>\t\n😀"))
            }

            it("ふつうの文字だけ → 何も除かない") {
                expect(export("色\t\r\n👨‍👩‍👧").hasRemovedCharacters) == false
            }
        }
    }

    // MARK: - Helpers

    private typealias Editor = CPYSnippetsEditorWindowController

    /// フォルダ 2 つ（1 つ目にスニペット 2 つ）を入れた保存層で、画面を開く
    private static func withEditor(isLibraryUsable: Bool = true, _ body: (Editor, SnippetStore) -> Void) {
        let stores = LibraryUnavailableSpec.makeStores()
        stores.snippets.importFolders([
            SnippetFolderRecord(id: "f1", index: 0, title: "メール", snippets: [
                SnippetRecord(id: "s1", index: 0, title: "お礼", content: "ありがとうございます"),
                SnippetRecord(id: "s2", index: 1, title: "日程", content: "いかがでしょうか")
            ]),
            SnippetFolderRecord(id: "f2", index: 1, title: "開発", snippets: [])
        ])
        AppEnvironment.push(historyStore: stores.history, snippetStore: stores.snippets, isLibraryUsable: isLibraryUsable)
        defer { AppEnvironment.popLast() }
        let editor = Editor()
        body(editor, stores.snippets)
        editor.close()
    }

    private static func snippet(_ id: String, in store: SnippetStore) -> SnippetRecord? {
        return store.folders().flatMap { $0.snippets }.first { $0.id == id }
    }

    private static func type(_ text: String, into editor: Editor) {
        editor.textView.string = text
        editor.textDidChange(Notification(name: NSText.didChangeNotification))
    }

    // MARK: - Keys

    private static func keySpecs() {
        describe("キー操作の判定") {
            func action(_ keyCode: UInt16, _ character: String?, _ flags: NSEvent.ModifierFlags = [],
                        editing: Bool = false, yields: Bool = false) -> SnippetEditorKeyAction? {
                return SnippetEditorKeyAction.action(keyCode: keyCode, character: character, modifiers: flags, isEditingText: editing,
                                                     yieldsKeys: yields)
            }

            it("⌘N・⇧⌘N → 入力中でも、スニペット・フォルダを足す") {
                expect(action(45, "n", .command)) == .addSnippet
                expect(action(45, "n", [.command, .shift], editing: true)) == .addFolder
            }

            it("⌘⌫ → 一覧では削除し、入力中は文字の削除に譲る") {
                expect(action(51, "\u{7f}", .command)) == .delete
                expect(action(51, "\u{7f}", .command, editing: true)) == nil
                expect(action(51, "\u{7f}")) == nil
            }

            it("Esc → 入力中は入力を終え、それ以外は閉じる") {
                expect(action(53, nil, editing: true)) == .endEditing
                expect(action(53, nil)) == .close
            }

            it("変換中・ショートカットの記録中 → 横取りしない") {
                expect(action(53, nil, editing: true, yields: true)) == nil
                expect(action(45, "n", .command, yields: true)) == nil
            }
        }
    }

    // MARK: - Editing

    private static func editingSpecs() {
        describe("入力の保存") {
            it("本文を書き換える → 選んでいるスニペットに保存される") {
                withEditor { editor, store in
                    editor.select(editor.folders[0].snippets[0])
                    type("新しい本文", into: editor)
                    expect(snippet("s1", in: store)?.content) == "新しい本文"
                    expect(snippet("s2", in: store)?.content) == "いかがでしょうか"
                }
            }

            it("別のスニペットへ移ってから書き換える → 前のスニペットは変わらない") {
                withEditor { editor, store in
                    editor.select(editor.folders[0].snippets[0])
                    editor.select(editor.folders[0].snippets[1])
                    expect(editor.textView.string) == "いかがでしょうか"
                    type("変更後", into: editor)
                    expect(snippet("s1", in: store)?.content) == "ありがとうございます"
                    expect(snippet("s2", in: store)?.content) == "変更後"
                }
            }

            it("名前を変える → 保存され、空にしたときは元の名前へ戻る") {
                withEditor { editor, store in
                    editor.select(editor.folders[0].snippets[0])
                    editor.titleField.stringValue = "お礼 2"
                    editor.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
                    expect(snippet("s1", in: store)?.title) == "お礼 2"
                    editor.titleField.stringValue = ""
                    editor.controlTextDidEndEditing(Notification(name: NSControl.textDidEndEditingNotification))
                    expect(snippet("s1", in: store)?.title) == "お礼 2"
                    expect(editor.titleField.stringValue) == "お礼 2"
                }
            }

            it("「メニューに表示」を切る → フォルダにもスニペットにも保存される") {
                withEditor { editor, store in
                    editor.select(editor.folders[0].snippets[1])
                    editor.enableSwitch.performClick(nil)
                    expect(snippet("s2", in: store)?.enable) == false
                    editor.select(editor.folders[1])
                    editor.enableSwitch.performClick(nil)
                    expect(store.folders().map { $0.enable }) == [true, false]
                }
            }

            it("暗号鍵が使えない → 入力も追加も保存しない") {
                withEditor(isLibraryUsable: false) { editor, store in
                    editor.select(editor.folders[0].snippets[0])
                    expect(editor.textView.isEditable) == false
                    expect(editor.titleField.isEnabled) == false
                    type("書けない", into: editor)
                    editor.addSnippet()
                    expect(snippet("s1", in: store)?.content) == "ありがとうございます"
                    expect(store.folders()[0].snippets.count) == 2
                }
            }
        }
    }

    // MARK: - List

    private static func listSpecs() {
        describe("一覧の操作") {
            it("スニペットを足す → 選んでいるフォルダに入り、すぐ名前を打てる") {
                withEditor { editor, store in
                    editor.select(editor.folders[1])
                    editor.addSnippet()
                    expect(store.folders()[1].snippets.count) == 1
                    expect(editor.displayedItem as AnyObject) === editor.folders[1].snippets[0]
                    expect(editor.titleField.currentEditor()) != nil
                }
            }

            it("フォルダを足す → 末尾に入り、選ばれる") {
                withEditor { editor, store in
                    editor.addFolder()
                    expect(store.folders().count) == 3
                    expect(editor.displayedItem as AnyObject) === editor.folders[2]
                }
            }

            it("削除する → 保存層からも消え、近くの項目が選ばれる。最後の 1 つを消しても壊れない") {
                withEditor { editor, store in
                    editor.delete(editor.folders[0].snippets[1])
                    expect(snippet("s2", in: store)) == nil
                    expect(editor.displayedItem) != nil
                    editor.delete(editor.folders[1])
                    editor.delete(editor.folders[0])
                    expect(store.folders()).to(beEmpty())
                    expect(editor.displayedItem) == nil
                    expect(editor.detailView.isHidden) == true
                }
            }

            it("フォルダが無い → スニペットの追加は選べず、フォルダの追加は選べる") {
                withEditor { editor, _ in
                    expect(editor.makeAddMenu().items.map { $0.isEnabled }) == [true, true]
                    editor.folders.reversed().forEach { editor.delete($0) }
                    expect(editor.makeAddMenu().items.map { $0.isEnabled }) == [false, true]
                }
            }

            it("フォルダを選ぶ → ショートカットの欄が出て、本文の欄は隠れる") {
                withEditor { editor, _ in
                    editor.select(editor.folders[0])
                    expect(editor.folderCard.isHidden) == false
                    expect(editor.textScrollView.isHidden) == true
                    editor.select(editor.folders[0].snippets[0])
                    expect(editor.folderCard.isHidden) == true
                    expect(editor.textScrollView.isHidden) == false
                }
            }

            it("メニューに出さない項目 → 一覧に「オフ」と出る") {
                let cell = SnippetOutlineCell()
                cell.configure(title: "a", isFolder: false, isEnabled: false)
                expect(cell.statusLabel.isHidden) == false
                cell.configure(title: "a", isFolder: false, isEnabled: true)
                expect(cell.statusLabel.isHidden) == true
            }

            it("部品がはみ出さず、重ならない") {
                withEditor { editor, _ in
                    for item in [editor.folders[0], editor.folders[0].snippets[0]] as [AnyObject] {
                        editor.select(item)
                        editor.window?.layoutIfNeeded()
                        PreferencesLayoutSpec.checkLayout(of: editor.detailView, name: "snippet")
                    }
                }
            }
        }
    }
}
