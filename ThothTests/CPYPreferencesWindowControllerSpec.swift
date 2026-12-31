//
//  CPYPreferencesWindowControllerSpec.swift
//
//  ThothTests
//

import AppKit
import Quick
import Nimble
@testable import Thoth

class CPYPreferencesWindowControllerSpec: QuickSpec {

    override class func spec() {
        keyActionSpecs()
        paneSpecs()
        controlSpecs()
        historyPaneSpecs()
        aboutPaneSpecs()
    }

    // MARK: - Keys

    private static func keyActionSpecs() {
        describe("キー操作の判定") {
            let escKeyCode: UInt16 = 53
            func action(_ keyCode: UInt16, _ characters: String = "", _ flags: NSEvent.ModifierFlags = [],
                        recording: Bool = false) -> PreferencesKeyAction? {
                return PreferencesKeyAction.action(keyCode: keyCode, characters: characters, flags: flags, isRecordingShortcut: recording)
            }

            it("Esc かつショートカット非記録中なら閉じる") {
                expect(action(escKeyCode)) == .close
            }

            it("ショートカット記録中の Esc・⌘1 → 何もしない（記録に使う）") {
                expect(action(escKeyCode, recording: true)) == nil
                expect(action(18, "1", .command, recording: true)) == nil
            }

            it("Esc 以外のキーでは閉じない") {
                expect(action(36, "\r")) == nil
                expect(action(49, " ")) == nil
            }

            it("⌘1〜⌘8 → 左の一覧の並び順で切り替わる") {
                expect((1...8).map { action(0, "\($0)", .command) }) == PreferencePane.allCases.map { .select($0) }
            }

            it("範囲外の数字・⌘ なし・ほかの修飾キー付き → 何もしない") {
                expect(action(0, "0", .command)) == nil
                expect(action(0, "9", .command)) == nil
                expect(action(0, "1")) == nil
                expect(action(0, "1", [.command, .shift])) == nil
            }
        }
    }

    // MARK: - Panes

    private static func paneSpecs() {
        describe("左の一覧") {
            it("一覧で選んだ画面が右に出る") {
                let controller = PreferencesViewController()
                _ = controller.view
                expect(controller.selectedPane) == .general
                controller.tableView.selectRowIndexes(IndexSet(integer: PreferencePane.beta.rawValue), byExtendingSelection: false)
                expect(controller.selectedPane) == .beta
            }

            it("⌘ を押したときの札 → すべての画面に番号が付く") {
                let controller = PreferencesViewController()
                let window = NSWindow(contentViewController: controller)
                window.isReleasedWhenClosed = false
                window.layoutIfNeeded()
                expect(controller.shortcutHints.map { $0.key }) == ["⌘1", "⌘2", "⌘3", "⌘4", "⌘5", "⌘6", "⌘7", "⌘8"]
                window.close()
            }
        }
    }

    // MARK: - Controls

    private static func controlSpecs() {
        describe("件数や文字数の入力欄") {
            it("数字 → その値になり、全角の数字と前後の空白も受け付ける") {
                expect(PreferenceNumberField.value(from: "30")) == 30
                expect(PreferenceNumberField.value(from: " ３０ ")) == 30
                expect(PreferenceNumberField.value(from: "0")) == 0
            }

            it("数字でない・負の数 → 受け付けない") {
                for text in ["", "abc", "-1", "3.5"] {
                    expect(PreferenceNumberField.value(from: text)).to(beNil(), description: text)
                }
            }

            it("大きすぎる数 → 上限に収める") {
                expect(PreferenceNumberField.value(from: "99999")) == 99_999
                expect(PreferenceNumberField.value(from: "100000")) == 99_999
            }

            it("保存する件数に 0 を入れる → 保存せず、元の件数へ戻す（0 は上限なしの扱いになるため）") {
                let suiteName = "PreferencesHistorySizeSpec"
                guard let defaults = UserDefaults(suiteName: suiteName) else { fail("defaults"); return }
                AppEnvironment.push(environment: Environment(defaults: defaults))
                defer {
                    AppEnvironment.popLast()
                    defaults.removePersistentDomain(forName: suiteName)
                }
                let key = Constants.UserDefaults.maxHistorySize
                defaults.set(40, forKey: key)
                let pane = CPYHistoryPreferenceViewController()
                func numberFields(in view: NSView) -> [PreferenceNumberField] {
                    return view.subviews.flatMap { ($0 as? PreferenceNumberField).map { [$0] } ?? numberFields(in: $0) }
                }
                let field = numberFields(in: pane.view).first
                func enter(_ text: String) {
                    field?.stringValue = text
                    field?.controlTextDidEndEditing(Notification(name: NSControl.textDidEndEditingNotification))
                }
                enter("0")
                expect(field?.stringValue) == "40"
                expect(defaults.integer(forKey: key)) == 40
                enter("1")
                expect(defaults.integer(forKey: key)) == 1
            }

            it("数字でない入力を終える → 保存せず、元の値へ戻す") {
                var stored = 30
                let field = PreferenceNumberField(read: { stored }, write: { stored = $0 }, enabledWhen: { true })
                field.reload()
                field.stringValue = "abc"
                field.controlTextDidEndEditing(Notification(name: NSControl.textDidEndEditingNotification))
                expect(stored) == 30
                expect(field.stringValue) == "30"
                field.stringValue = "50"
                field.controlTextDidEndEditing(Notification(name: NSControl.textDidEndEditingNotification))
                expect(stored) == 50
            }
        }

        describe("スイッチとポップアップ") {
            it("押すと保存し、設定が変わっていれば読み直しで表示が合う") {
                var stored = false
                let control = PreferenceSwitch(read: { stored }, write: { stored = $0 }, enabledWhen: { true })
                control.reload()
                expect(control.state) == .off
                control.performClick(nil)
                expect(stored) == true
                stored = false
                control.reload()
                expect(control.state) == .off
            }

            it("項目を選ぶ → 並び順ではなく、その項目の値を保存する") {
                var stored = 0
                let items = [PreferencePopUp.Item(title: "a", value: 1), PreferencePopUp.Item(title: "b", value: 0)]
                let popUp = PreferencePopUp(items: items, read: { stored }, write: { stored = $0 }, enabledWhen: { true })
                popUp.reload()
                expect(popUp.titleOfSelectedItem) == "b"
                popUp.selectItem(at: 0)
                popUp.sendAction(popUp.action, to: popUp.target)
                expect(stored) == 1
            }
        }
    }

    // MARK: - History Pane

    private static func historyPaneSpecs() {
        describe("同じ内容をもう一度コピーしたとき") {
            let suiteName = "PreferencesDuplicatePolicySpec"

            // 旧バージョンと同じ 2 つの真偽値で保存する。戻しても設定が残るように
            it("3 つの選択肢 → 保存して読み直しても同じ選択肢に戻る") {
                guard let defaults = UserDefaults(suiteName: suiteName) else { fail("defaults"); return }
                defer { defaults.removePersistentDomain(forName: suiteName) }
                for policy in DuplicateCopyPolicy.allCases {
                    policy.save(to: defaults)
                    expect(DuplicateCopyPolicy.load(from: defaults)) == policy
                }
            }

            it("旧バージョンの設定の組み合わせ → 実際の動きと同じ選択肢になる") {
                expect(DuplicateCopyPolicy(copiesSameHistory: true, overwritesSameHistory: true)) == .moveToTop
                expect(DuplicateCopyPolicy(copiesSameHistory: true, overwritesSameHistory: false)) == .keepBoth
                expect(DuplicateCopyPolicy(copiesSameHistory: false, overwritesSameHistory: true)) == .ignore
                expect(DuplicateCopyPolicy(copiesSameHistory: false, overwritesSameHistory: false)) == .keepBoth
            }
        }

        describe("保存する種類") {
            it("履歴の保存で使う種類が、すべて並んでいる") {
                expect(Set(CPYHistoryPreferenceViewController.storeTypes.map { $0.0 })) == Set(CPYClipData.availableTypesString)
            }
        }
    }

    // MARK: - About Pane

    private static func aboutPaneSpecs() {
        describe("Thoth について") {
            typealias AboutVC = CPYAboutPreferenceViewController

            func find(_ identifier: NSUserInterfaceItemIdentifier, in view: NSView) -> NSView? {
                if view.identifier == identifier { return view }
                return view.subviews.lazy.compactMap { find(identifier, in: $0) }.first
            }

            it("アプリアイコン・バージョン・ライセンスのボタンがある") {
                let view = AboutVC().view
                expect((find(AboutVC.ViewID.icon, in: view) as? NSImageView)?.image) != nil
                expect((find(AboutVC.ViewID.version, in: view) as? NSTextField)?.stringValue.isEmpty) == false
                expect((find(AboutVC.ViewID.licenses, in: view) as? NSButton)?.action) != nil
            }

            it("リリース日が無い（開発ビルド）→ バージョンだけを出す") {
                let version = L10n.prefVersionFormat("1.0.0")
                expect(AboutVC.versionText(version: "1.0.0", releaseDate: nil)) == version
                expect(AboutVC.versionText(version: "1.0.0", releaseDate: " ")) == version
                expect(AboutVC.versionText(version: "1.0.0", releaseDate: "2026-01-02")).to(contain("2026-01-02"))
            }
        }
    }
}
