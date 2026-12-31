import Quick
import Nimble
import AppKit
@testable import Thoth

// MARK: - Status Item Menu Tests
//
// メニューバーのアイコンのクリックで開くものと、右クリックのメニューの内容。

class StatusItemMenuSpec: QuickSpec {

    override class func spec() {
        clickSpecs()
        menuSpecs()
        buttonSpecs()
    }

    // MARK: - Click

    private static func clickSpecs() {
        describe("アイコンのクリックで開くもの") {

            it("左クリック → パネル") {
                expect(MenuManager.statusItemClickAction(eventType: .leftMouseUp, modifierFlags: [])) == .togglePanel
            }

            it("右クリック → メニュー（修飾キーがあっても同じ）") {
                expect(MenuManager.statusItemClickAction(eventType: .rightMouseUp, modifierFlags: [])) == .showMenu
                expect(MenuManager.statusItemClickAction(eventType: .rightMouseUp, modifierFlags: .command)) == .showMenu
            }

            it("⌃ + 左クリック → メニュー") {
                expect(MenuManager.statusItemClickAction(eventType: .leftMouseUp, modifierFlags: .control)) == .showMenu
                expect(MenuManager.statusItemClickAction(eventType: .leftMouseUp, modifierFlags: [.control, .capsLock])) == .showMenu
            }

            it("⌃ 以外の修飾キー + 左クリック → パネル") {
                expect(MenuManager.statusItemClickAction(eventType: .leftMouseUp, modifierFlags: [.command, .option, .shift])) == .togglePanel
            }

            it("マウス以外からの操作（イベントなし・キー入力） → パネル") {
                expect(MenuManager.statusItemClickAction(eventType: nil, modifierFlags: [])) == .togglePanel
                expect(MenuManager.statusItemClickAction(eventType: .keyDown, modifierFlags: .control)) == .togglePanel
            }
        }
    }

    // MARK: - Menu

    private static func menuSpecs() {
        describe("右クリックのメニュー") {

            it("環境設定・区切り線・終了の順に並ぶ") {
                let menu = MenuManager.makeStatusItemMenu(target: nil)
                expect(menu.items.map { $0.isSeparatorItem ? "-" : $0.title }) == [L10n.preferences, "-", L10n.quitThoth]
            }

            it("各項目が AppDelegate の対応する操作を呼び、選べる状態になる") {
                let delegate = AppDelegate()
                let menu = MenuManager.makeStatusItemMenu(target: delegate)
                menu.update()
                let items = menu.items.filter { !$0.isSeparatorItem }
                expect(items.map { $0.action }) == [#selector(AppDelegate.showPreferenceWindow), #selector(AppDelegate.terminate)]
                expect(items.allSatisfy { $0.target === delegate && $0.isEnabled }) == true
            }

            it("delegate を持たない（開いてもキー入力の受け取りを始めない）") {
                expect(MenuManager.makeStatusItemMenu(target: nil).delegate == nil) == true
            }
        }
    }

    // MARK: - Button

    private static func buttonSpecs() {
        describe("アイコンのボタン") {

            it("左右両方のクリックを受け取り、メニューは割り当てたままにしない") {
                let manager = MenuManager()
                manager.changeStatusItem(.black)
                defer { manager.changeStatusItem(.none) }
                guard let button = manager.statusItem?.button else {
                    fail("ステータスアイテムのボタンを作れなかった")
                    return
                }
                // sendAction(on:) は直前の設定を返す
                let mask = NSEvent.EventTypeMask(rawValue: UInt64(button.sendAction(on: [])))
                expect(mask.contains(.leftMouseUp)) == true
                expect(mask.contains(.rightMouseUp)) == true
                expect(manager.statusItem?.menu == nil) == true
            }
        }
    }
}
