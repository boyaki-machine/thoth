import Quick
import Nimble
import AppKit
@testable import Thoth

/// 調査用のデバッグ情報（ベータ機能「デバッグ情報を保存する」）のスペック。
/// 利用者が有効にしたときだけ記録すること、記録に内容・項目名・アプリ名が入り込まないこと
/// （記録できる出来事が文字列を持たないこと）、本人だけが読める権限で保存し、消せることを固定する。
/// 実際の ~/Library/Logs は使わず、テストごとの一時フォルダに書く
class DebugLogSpec: QuickSpec {

    /// すべての出来事の例（ケースを足したらここにも足す）
    static let allEventSamples: [DebugEvent] = [
        .hotKeyReceived(menu: .copy, secureInput: true),
        .pickerShowRequested(menu: .history),
        .pickerShown(menu: .copy, onScreen: true, key: true, thothActive: false),
        .pickerState(menu: .secure, secureInput: true, hasReturnTarget: true),
        .pickerFirstKeyReceived(menu: .snippet, secureInput: true),
        .pickerClosed(menu: .secure),
        .pasteNoReturnTarget(delay: 0.15),
        .pasteActivationRequested(requested: true, accessibilityTrusted: true),
        .pasteReady(ready: true, elapsed: 0.21, frontmostIsTarget: true, keyboardFocus: .unknown),
        .pasteCommandDisabled,
        .pastePermissionChecked(trusted: true, allApplications: false, target: true),
        .pasteAccessibilityMissing,
        .pasteTargetNotAllowed,
        .snippetKeyTap(created: true),
        .pastePosted(keyCode: 9, thothActive: false),
        .pasteTyped(thothActive: false),
        .pasteSettled(thothActive: false, frontmostIsTarget: true),
        .preferencesFocusRestored,
        .secureInfoWindowVisible,
        .securePickerAlreadyVisible,
        .secureStaleFlagReset,
        .secureIgnoredWhileAuthenticating,
        .secureAuthenticationSkipped,
        .secureAuthenticationUnavailable(code: -6),
        .secureAuthenticationRequested,
        .secureAuthenticationError(isLocalAuthenticationError: true, code: -2),
        .secureAuthenticationFinished(success: true)
    ]

    override class func spec() {
        eventSpecs()
        fileSpecs()
    }

    // MARK: - 記録できる出来事
    private static func eventSpecs() {
        describe("記録できる出来事（DebugEvent）") {
            it("どの出来事も文字列を持たない（内容・項目名・アプリ名が型の上で入り込めない）") {
                func containsString(_ value: Any) -> Bool {
                    if value is String || value is Substring || value is NSString { return true }
                    return Mirror(reflecting: value).children.contains { containsString($0.value) }
                }
                for event in allEventSamples {
                    expect(containsString(event)).to(beFalse(), description: "\(event)")
                }
            }

            it("どの出来事も、分類と 1 行の説明を持つ") {
                for event in allEventSamples {
                    expect(["Paste", "CopyMenu", "HistoryMenu", "SnippetMenu", "SecureMenu"]).to(contain(event.category))
                    expect(event.message.isEmpty) == false
                    expect(event.message.contains("\n")) == false
                }
            }

            it("メニューの出来事は、そのメニューの分類で書く（コピーメニューの記録がセキュアメニューに混ざらない）") {
                func categories(_ menu: DebugEvent.Menu) -> Set<String> {
                    let events: [DebugEvent] = [
                        .hotKeyReceived(menu: menu, secureInput: true), .pickerShowRequested(menu: menu),
                        .pickerShown(menu: menu, onScreen: true, key: true, thothActive: true),
                        .pickerState(menu: menu, secureInput: true, hasReturnTarget: true),
                        .pickerFirstKeyReceived(menu: menu, secureInput: true), .pickerClosed(menu: menu)
                    ]
                    return Set(events.map { $0.category })
                }
                expect(DebugEvent.Menu.allCases.map(categories)) == [["CopyMenu"], ["HistoryMenu"], ["SnippetMenu"], ["SecureMenu"]]
            }

            it("貼り付け先の判定はアプリの識別子ではなく、真偽値とフォーカスの区分で書く") {
                let message = DebugEvent.pasteReady(ready: false, elapsed: 1.0, frontmostIsTarget: false, keyboardFocus: .other).message
                expect(message) == "ready=false after 1.000s frontmostIsTarget=false keyboardFocus=other"
            }
        }
    }

    // MARK: - ファイル
    private static func fileSpecs() {
        describe("デバッグ情報のファイル") {
            var directory: URL!
            var enabled = false
            var log: DebugLog!

            beforeEach {
                directory = FileManager.default.temporaryDirectory
                    .appendingPathComponent("ThothDebugLogSpec-\(UUID().uuidString)/Logs/Thoth", isDirectory: true)
                enabled = false
                log = DebugLog(directory: directory, maxFileSize: 400) { enabled }
            }
            afterEach {
                try? FileManager.default.removeItem(at: directory.deletingLastPathComponent().deletingLastPathComponent())
            }

            it("オフ（既定）の間は何も書かない。フォルダも作らない") {
                log.record(.secureAuthenticationRequested)
                log.waitUntilIdle()
                expect(FileManager.default.fileExists(atPath: directory.path)) == false
            }

            it("オンのときは時刻・分類・説明を 1 行ずつ追記する") {
                enabled = true
                log.record(.hotKeyReceived(menu: .secure, secureInput: true))
                log.record(.secureAuthenticationFinished(success: false))
                log.waitUntilIdle()
                let lines = (try? String(contentsOf: log.fileURL, encoding: .utf8))?.split(separator: "\n") ?? []
                expect(lines.count) == 2
                expect(lines.first?.hasSuffix("[SecureMenu] hotkey received (secureInput=true)")) == true
                expect(lines.last?.hasSuffix("[SecureMenu] authentication finished: success=false")) == true
            }

            it("本人だけが読める権限で保存する（フォルダ 0700・ファイル 0600）") {
                enabled = true
                log.record(.pasteCommandDisabled)
                log.waitUntilIdle()
                let directoryPermissions = (try? FileManager.default.attributesOfItem(atPath: directory.path))?[.posixPermissions] as? Int
                let filePermissions = (try? FileManager.default.attributesOfItem(atPath: log.fileURL.path))?[.posixPermissions] as? Int
                expect(directoryPermissions) == 0o700
                expect(filePermissions) == 0o600
            }

            it("上限を超えたら 1 世代だけ残して新しく始める（際限なく大きくならない）") {
                enabled = true
                for _ in 0..<40 { log.record(.pickerShowRequested(menu: .copy)) }
                log.waitUntilIdle()
                let size = (try? FileManager.default.attributesOfItem(atPath: log.fileURL.path))?[.size] as? Int ?? 0
                expect(size) <= 400 + 100
                expect(FileManager.default.fileExists(atPath: log.rotatedFileURL.path)) == true
                let files = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
                expect(Set(files)) == ["debug.log", "debug.1.log"]
            }

            it("消すと、世代を含めて保存済みのファイルが無くなる") {
                enabled = true
                for _ in 0..<40 { log.record(.pickerShowRequested(menu: .copy)) }
                log.deleteAll()
                log.waitUntilIdle()
                expect(FileManager.default.fileExists(atPath: log.fileURL.path)) == false
                expect(FileManager.default.fileExists(atPath: log.rotatedFileURL.path)) == false
            }
        }

        describe("環境設定（ベータ機能タブ）") {
            typealias BetaVC = CPYBetaPreferenceViewController

            it("「デバッグ情報を保存する」は既定でオフ") {
                let registered = UserDefaults.standard.volatileDomain(forName: UserDefaults.registrationDomain)
                expect(registered[Constants.Beta.saveDebugLog] as? Bool) == false
            }

            it("スイッチと、保存中の中身を確かめる「表示」ボタンがある") {
                func find(_ identifier: NSUserInterfaceItemIdentifier, in view: NSView) -> NSView? {
                    if view.identifier == identifier { return view }
                    return view.subviews.lazy.compactMap { find(identifier, in: $0) }.first
                }
                let view = BetaVC().view
                expect(find(BetaVC.ViewID.debugLogSwitch, in: view)).to(beAKindOf(PreferenceSwitch.self))
                expect((find(BetaVC.ViewID.debugLogShowButton, in: view) as? NSButton)?.action) != nil
            }

            it("何を保存しないかの説明が、日英を含むどの言語にもある") {
                let bundle = Bundle(for: AppDelegate.self)
                let notes = bundle.localizations.compactMap { localization -> String? in
                    guard let path = bundle.path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: localization),
                          let table = NSDictionary(contentsOfFile: path) as? [String: String] else { return nil }
                    return table["Beta Debug Log Note"]
                }
                expect(notes.count) >= 6
                expect(notes.allSatisfy { !$0.isEmpty }) == true
            }
        }
    }
}
