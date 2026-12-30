import AppKit
import Nimble
import Quick
@testable import Thoth

/// 選択パネルの出し方のスペック。
///
/// 他のアプリのパスワード欄にいる間（入力の保護がオンの間）、macOS は Thoth の前面化を断る。
/// 前面化に頼ると、ログイン画面でパネルが出ない・キー入力が届かない（v1.6.6 までの不具合）。
/// どのパネルも、Thoth が前面でないまま表示してキー入力を受け取れることを固定する
class PickerPanelPresentationSpec: QuickSpec {
    override class func spec() {
        panelSpecs()
        secureInfoWindowSpecs()
        preferencesFocusSpecs()
    }

    private static func makePickers() -> [NSPanel] {
        return [CPYHistoryPickerPanel(clips: []), CPYSecurePickerPanel(items: [], context: SecureSelectionContext())]
    }

    private static func panelSpecs() {
        describe("選択パネルの設定") {
            it("メイン・サブのどのパネルも、Thoth を前面にせずに表示でき、前面でなくても隠れない") {
                for panel in makePickers() + [CPYHistorySubPanel(), CPYSecureSubPanel()] {
                    let name = String(describing: type(of: panel))
                    expect(panel.styleMask.contains(.nonactivatingPanel)).to(beTrue(), description: name)
                    expect(panel.hidesOnDeactivate).to(beFalse(), description: name)
                }
            }

            it("キー入力を受け取るのはメインのパネルだけ（サブパネルはフォーカスを奪わない）") {
                expect(makePickers().map { $0.canBecomeKey }) == [true, true]
                expect([CPYHistorySubPanel(), CPYSecureSubPanel()].map { $0.canBecomeKey }) == [false, false]
            }
        }

        describe("選択パネルを表示したとき") {
            it("画面に出ている間だけ「画面に出ている」と判定する") {
                let panel = CPYHistoryPickerPanel(clips: [])
                defer { panel.close() }
                expect(PickerPanelSupport.isOnScreen(panel)) == false
                panel.orderFrontRegardless()
                expect(PickerPanelSupport.isOnScreen(panel)).toEventually(beTrue())
                panel.close()
                expect(PickerPanelSupport.isOnScreen(panel)).toEventually(beFalse())
            }
        }
    }

    private static func secureInfoWindowSpecs() {
        describe("セキュア情報確認ウィンドウを開いたままセキュアメニューを呼んだとき") {
            func prefersWindow(visible: Bool, frontmost: Bool, secureInput: Bool) -> Bool {
                return MenuManager.prefersSecureInfoWindow(isWindowVisible: visible, isThothFrontmost: frontmost,
                                                           isSecureInputEnabled: secureInput)
            }

            it("ウィンドウが無ければ、選択パネルを出す") {
                expect(prefersWindow(visible: false, frontmost: true, secureInput: false)) == false
                expect(prefersWindow(visible: false, frontmost: false, secureInput: true)) == false
            }

            it("Thoth で作業中なら、確認ウィンドウを使う（Thoth 自身のパスワード欄にいるときも）") {
                expect(prefersWindow(visible: true, frontmost: true, secureInput: false)) == true
                expect(prefersWindow(visible: true, frontmost: true, secureInput: true)) == true
            }

            it("他のアプリの普通の欄にいるなら、確認ウィンドウを前面に出す") {
                expect(prefersWindow(visible: true, frontmost: false, secureInput: false)) == true
            }

            it("他のアプリのパスワード欄にいるなら、前面化を断られるので選択パネルを出す") {
                expect(prefersWindow(visible: true, frontmost: false, secureInput: true)) == false
            }
        }
    }

    private static func preferencesFocusSpecs() {
        describe("設定ウィンドウを開いたまま、選択せずにパネルを閉じたとき") {
            it("設定ウィンドウで作業中に開いたパネルなら、設定ウィンドウへフォーカスを戻す") {
                expect(MenuManager.returnsFocusToPreferences(isWindowVisible: true, wasThothFrontmost: true)) == true
            }

            it("他のアプリで作業中に開いたパネルなら、前面を奪わない") {
                expect(MenuManager.returnsFocusToPreferences(isWindowVisible: true, wasThothFrontmost: false)) == false
            }

            it("設定ウィンドウが開いていなければ、何もしない") {
                expect(MenuManager.returnsFocusToPreferences(isWindowVisible: false, wasThothFrontmost: true)) == false
            }
        }

        describe("Thoth が最前面かの判定") {
            it("最前面のアプリが Thoth 自身のときだけ、最前面と判定する") {
                expect(CallerAppActivator.isThoth(processIdentifier: 100, ownProcessIdentifier: 100)) == true
                expect(CallerAppActivator.isThoth(processIdentifier: 200, ownProcessIdentifier: 100)) == false
                expect(CallerAppActivator.isThoth(processIdentifier: nil, ownProcessIdentifier: 100)) == false
            }
        }
    }
}
