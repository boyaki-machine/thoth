import Foundation
import Quick
import Nimble
import Magnet
import Carbon
@testable import Thoth

// グローバルホットキー（`HotKeyService`）の永続化と移行。
//
// キーの組み合わせは UserDefaults に `KeyCombo` のアーカイブとして保存する。
// 旧 Clipy 形式（`Constants.UserDefaults.hotKeys` の辞書）からの移行は
// `migrateNewKeyCombo` フラグで一度だけ走るため、各テストは beforeEach で
// 関係する UserDefaults のキーを消してから始め、afterEach で後始末する
// （UserDefaults.standard を共有するので、消し忘れると他のテストへ漏れる）。
class HotKeyServiceSpec: QuickSpec {
    override class func spec() {
        migrateHotKeySpecs()
        saveHotKeySpecs()
        secureHotKeySpecs()
        keyCombosSpecs()
        clearHistoryHotKeySpecs()
        folderHotKeySpecs()
    }

    private static func migrateHotKeySpecs() {
        describe("旧形式からの移行（setupDefaultHotKeys）") {

            beforeEach {
                let defaults = UserDefaults.standard
                defaults.removeObject(forKey: Constants.UserDefaults.hotKeys)
                defaults.removeObject(forKey: Constants.HotKey.migrateNewKeyCombo)
                defaults.removeObject(forKey: Constants.HotKey.mainKeyCombo)
                defaults.removeObject(forKey: Constants.HotKey.historyKeyCombo)
                defaults.removeObject(forKey: Constants.HotKey.snippetKeyCombo)
                // register した値は removeObject では消えないので、実行順によらず既定値から始める
                defaults.register(defaults: [Constants.UserDefaults.hotKeys: HotKeyService.defaultKeyCombos])
                defaults.synchronize()
            }

            it("既定設定のまま移行すると、移行済みフラグが立ち、既定のキー組み合わせが保存される") {
                let service = HotKeyService()
                expect(service.mainKeyCombo) == nil
                expect(service.historyKeyCombo) == nil
                expect(service.snippetKeyCombo) == nil

                let defaults = UserDefaults.standard

                expect(defaults.bool(forKey: Constants.HotKey.migrateNewKeyCombo)) == false
                service.setupDefaultHotKeys()
                expect(defaults.bool(forKey: Constants.HotKey.migrateNewKeyCombo)) == true

                expect(service.mainKeyCombo) != nil
                expect(service.mainKeyCombo?.QWERTYKeyCode) == 9
                expect(service.mainKeyCombo?.modifiers) == 768
                expect(service.mainKeyCombo?.doubledModifiers) == false
                expect(service.mainKeyCombo?.keyEquivalent.uppercased()) == "V"

                expect(service.historyKeyCombo) != nil
                expect(service.historyKeyCombo?.QWERTYKeyCode) == 9
                expect(service.historyKeyCombo?.modifiers) == 4352
                expect(service.historyKeyCombo?.doubledModifiers) == false
                expect(service.historyKeyCombo?.keyEquivalent.uppercased()) == "V"

                expect(service.snippetKeyCombo) != nil
                expect(service.snippetKeyCombo?.QWERTYKeyCode) == 11
                expect(service.snippetKeyCombo?.modifiers) == 768
                expect(service.snippetKeyCombo?.doubledModifiers) == false
                expect(service.snippetKeyCombo?.keyEquivalent.uppercased()) == "B"
            }

            it("変更済みの旧設定を移行すると、ユーザーが設定したキー組み合わせがそのまま引き継がれる") {
                let service = HotKeyService()
                expect(service.mainKeyCombo) == nil
                expect(service.historyKeyCombo) == nil
                expect(service.snippetKeyCombo) == nil

                let defaults = UserDefaults.standard
                let defaultKeyCombos: [String: Any] = [Constants.Menu.clip: ["keyCode": 0, "modifiers": 4352],
                                                       Constants.Menu.history: ["keyCode": 9, "modifiers": 768],
                                                       Constants.Menu.snippet: ["keyCode": 11, "modifiers": 4352]]
                defaults.register(defaults: [Constants.UserDefaults.hotKeys: defaultKeyCombos])
                defaults.synchronize()

                expect(defaults.bool(forKey: Constants.HotKey.migrateNewKeyCombo)) == false
                service.setupDefaultHotKeys()
                expect(defaults.bool(forKey: Constants.HotKey.migrateNewKeyCombo)) == true

                expect(service.mainKeyCombo) != nil
                expect(service.mainKeyCombo?.QWERTYKeyCode) == 0
                expect(service.mainKeyCombo?.modifiers) == 4352
                expect(service.mainKeyCombo?.doubledModifiers) == false
                expect(service.mainKeyCombo?.keyEquivalent.uppercased()) == "A"

                expect(service.historyKeyCombo) != nil
                expect(service.historyKeyCombo?.QWERTYKeyCode) == 9
                expect(service.historyKeyCombo?.modifiers) == 768
                expect(service.historyKeyCombo?.doubledModifiers) == false
                expect(service.historyKeyCombo?.keyEquivalent.uppercased()) == "V"

                expect(service.snippetKeyCombo) != nil
                expect(service.snippetKeyCombo?.QWERTYKeyCode) == 11
                expect(service.snippetKeyCombo?.modifiers) == 4352
                expect(service.snippetKeyCombo?.doubledModifiers) == false
                expect(service.snippetKeyCombo?.keyEquivalent.uppercased()) == "B"
            }

            afterEach {
                let defaults = UserDefaults.standard
                defaults.removeObject(forKey: Constants.UserDefaults.hotKeys)
                defaults.removeObject(forKey: Constants.HotKey.migrateNewKeyCombo)
                defaults.removeObject(forKey: Constants.HotKey.mainKeyCombo)
                defaults.removeObject(forKey: Constants.HotKey.historyKeyCombo)
                defaults.removeObject(forKey: Constants.HotKey.snippetKeyCombo)
                defaults.synchronize()
            }
        }
    }

    private static func saveHotKeySpecs() {
        describe("キー組み合わせの保存・読み出し") {

            beforeEach {
                let defaults = UserDefaults.standard
                defaults.set(true, forKey: Constants.HotKey.migrateNewKeyCombo)
                defaults.removeObject(forKey: Constants.HotKey.mainKeyCombo)
                defaults.removeObject(forKey: Constants.HotKey.historyKeyCombo)
                defaults.removeObject(forKey: Constants.HotKey.snippetKeyCombo)
                defaults.synchronize()
            }

            it("change で指定した組み合わせが UserDefaults に保存され、nil を渡すと保存も消える") {
                let service = HotKeyService()
                expect(service.mainKeyCombo) == nil
                expect(service.historyKeyCombo) == nil
                expect(service.snippetKeyCombo) == nil

                let defautls = UserDefaults.standard
                expect(defautls.savedKeyCombo(forKey: Constants.HotKey.mainKeyCombo)) == nil
                expect(defautls.savedKeyCombo(forKey: Constants.HotKey.historyKeyCombo)) == nil
                expect(defautls.savedKeyCombo(forKey: Constants.HotKey.snippetKeyCombo)) == nil

                service.setupDefaultHotKeys()
                expect(service.mainKeyCombo) == nil
                expect(service.historyKeyCombo) == nil
                expect(service.snippetKeyCombo) == nil

                let mainKeyCombo = KeyCombo(QWERTYKeyCode: 9, carbonModifiers: 768)
                let historyKeyCombo = KeyCombo(doubledCocoaModifiers: .command)
                let snippetKeyCombo = KeyCombo(QWERTYKeyCode: 0, cocoaModifiers: .shift)

                service.change(with: .main, keyCombo: mainKeyCombo)
                service.change(with: .history, keyCombo: historyKeyCombo)
                service.change(with: .snippet, keyCombo: snippetKeyCombo)

                let savedMainKeyCombo = defautls.savedKeyCombo(forKey: Constants.HotKey.mainKeyCombo)
                let savedHistoryKeyCombo = defautls.savedKeyCombo(forKey: Constants.HotKey.historyKeyCombo)
                let savedSnippetKeyCombo = defautls.savedKeyCombo(forKey: Constants.HotKey.snippetKeyCombo)

                expect(savedMainKeyCombo) != nil
                expect(savedMainKeyCombo?.QWERTYKeyCode) == 9
                expect(savedMainKeyCombo?.modifiers) == 768
                expect(savedMainKeyCombo?.doubledModifiers) == false
                expect(savedMainKeyCombo?.keyEquivalent.uppercased()) == "V"

                expect(savedHistoryKeyCombo) != nil
                expect(savedHistoryKeyCombo?.QWERTYKeyCode) == 0
                expect(savedHistoryKeyCombo?.modifiers) == cmdKey
                expect(savedHistoryKeyCombo?.doubledModifiers) == true
                expect(savedHistoryKeyCombo?.keyEquivalent.uppercased()) == ""

                expect(savedSnippetKeyCombo) != nil
                expect(savedSnippetKeyCombo?.QWERTYKeyCode) == 0
                expect(savedSnippetKeyCombo?.modifiers) == shiftKey
                expect(savedSnippetKeyCombo?.doubledModifiers) == false
                expect(savedSnippetKeyCombo?.keyEquivalent.uppercased()) == "A"

                service.change(with: .main, keyCombo: nil)
                expect(service.mainKeyCombo) == nil
                expect(defautls.savedKeyCombo(forKey: Constants.HotKey.mainKeyCombo)) == nil
            }

            it("保存済みのアーカイブがあれば、起動時（setupDefaultHotKeys）にそれを読み戻す") {
                let mainKeyCombo = KeyCombo(QWERTYKeyCode: 9, carbonModifiers: 768)
                let historyKeyCombo = KeyCombo(doubledCocoaModifiers: .command)
                let snippetKeyCombo = KeyCombo(QWERTYKeyCode: 0, cocoaModifiers: .shift)

                let defaults = UserDefaults.standard
                defaults.setArchiveData(mainKeyCombo!, forKey: Constants.HotKey.mainKeyCombo)
                defaults.setArchiveData(historyKeyCombo!, forKey: Constants.HotKey.historyKeyCombo)
                defaults.setArchiveData(snippetKeyCombo!, forKey: Constants.HotKey.snippetKeyCombo)

                let service = HotKeyService()
                expect(service.mainKeyCombo) == nil
                expect(service.historyKeyCombo) == nil
                expect(service.snippetKeyCombo) == nil

                service.setupDefaultHotKeys()

                expect(service.mainKeyCombo) != nil
                expect(service.mainKeyCombo?.QWERTYKeyCode) == 9
                expect(service.mainKeyCombo?.modifiers) == 768
                expect(service.mainKeyCombo?.doubledModifiers) == false
                expect(service.mainKeyCombo?.keyEquivalent.uppercased()) == "V"

                expect(service.historyKeyCombo) != nil
                expect(service.historyKeyCombo?.QWERTYKeyCode) == 0
                expect(service.historyKeyCombo?.modifiers) == cmdKey
                expect(service.historyKeyCombo?.doubledModifiers) == true
                expect(service.historyKeyCombo?.keyEquivalent.uppercased()) == ""

                expect(service.snippetKeyCombo) != nil
                expect(service.snippetKeyCombo?.QWERTYKeyCode) == 0
                expect(service.snippetKeyCombo?.modifiers) == shiftKey
                expect(service.snippetKeyCombo?.doubledModifiers) == false
                expect(service.snippetKeyCombo?.keyEquivalent.uppercased()) == "A"
            }

            afterEach {
                let defaults = UserDefaults.standard
                defaults.removeObject(forKey: Constants.UserDefaults.hotKeys)
                defaults.removeObject(forKey: Constants.HotKey.migrateNewKeyCombo)
                defaults.removeObject(forKey: Constants.HotKey.mainKeyCombo)
                defaults.removeObject(forKey: Constants.HotKey.historyKeyCombo)
                defaults.removeObject(forKey: Constants.HotKey.snippetKeyCombo)
                defaults.synchronize()
            }
        }
    }

    private static func keyCombosSpecs() {
        describe("既定のキー組み合わせ") {
            it("メイン ⌘⇧V・履歴 ⌘⌃V・スニペット ⌘⇧B の keyCode と修飾キーを返す") {
                let keyCombos = HotKeyService.defaultKeyCombos
                let mainCombos = keyCombos[Constants.Menu.clip] as? [String: Int]
                let historyCombos = keyCombos[Constants.Menu.history] as? [String: Int]
                let snippetCombos = keyCombos[Constants.Menu.snippet] as? [String: Int]

                expect(mainCombos?["keyCode"]) == 9
                expect(mainCombos?["modifiers"]) == 768

                expect(historyCombos?["keyCode"]) == 9
                expect(historyCombos?["modifiers"]) == 4352

                expect(snippetCombos?["keyCode"]) == 11
                expect(snippetCombos?["modifiers"]) == 768
            }
        }
    }

    private static func clearHistoryHotKeySpecs() {
        describe("履歴クリアのホットキー") {
            beforeEach {
                let defaults = UserDefaults.standard
                defaults.removeObject(forKey: Constants.HotKey.clearHistoryKeyCombo)
                defaults.synchronize()
            }

            it("登録すると保存され読み戻せる。nil を渡すと登録も保存も消える") {
                let service = HotKeyService()

                expect(service.clearHistoryKeyCombo) == nil

                let keyCombo = KeyCombo(QWERTYKeyCode: 10, carbonModifiers: cmdKey)
                service.changeClearHistoryKeyCombo(keyCombo)

                expect(service.clearHistoryKeyCombo) != nil
                expect(service.clearHistoryKeyCombo) == keyCombo

                let savedData = UserDefaults.standard.object(forKey: Constants.HotKey.clearHistoryKeyCombo) as? Data
                let savedKeyCombo = NSKeyedUnarchiver.unarchiveObject(with: savedData!) as? KeyCombo
                expect(savedKeyCombo) == keyCombo

                service.changeClearHistoryKeyCombo(nil)
                expect(service.clearHistoryKeyCombo) == nil
            }

            afterEach {
                let defaults = UserDefaults.standard
                defaults.removeObject(forKey: Constants.HotKey.clearHistoryKeyCombo)
                defaults.synchronize()
            }
        }
    }

    private static func folderHotKeySpecs() {
        describe("スニペットフォルダのホットキー") {
            beforeEach {
                let defaults = UserDefaults.standard
                defaults.removeObject(forKey: Constants.HotKey.folderKeyCombos)
                defaults.synchronize()
            }

            it("フォルダ識別子ごとに登録・上書き・解除ができる") {
                let service = HotKeyService()

                let identifier = NSUUID().uuidString
                expect(service.snippetKeyCombo(forIdentifier: identifier)) == nil

                let keyCombo = KeyCombo(QWERTYKeyCode: 0, carbonModifiers: cmdKey)!
                service.registerSnippetHotKey(with: identifier, keyCombo: keyCombo)

                expect(service.snippetKeyCombo(forIdentifier: identifier)) != nil
                expect(service.snippetKeyCombo(forIdentifier: identifier)) == keyCombo

                let changeKeyCombo = KeyCombo(doubledCarbonModifiers: shiftKey)!
                service.registerSnippetHotKey(with: identifier, keyCombo: changeKeyCombo)

                expect(service.snippetKeyCombo(forIdentifier: identifier)) != keyCombo
                expect(service.snippetKeyCombo(forIdentifier: identifier)) == changeKeyCombo

                service.unregisterSnippetHotKey(with: identifier)
                expect(service.snippetKeyCombo(forIdentifier: identifier)) == nil
            }

            afterEach {
                let defaults = UserDefaults.standard
                defaults.removeObject(forKey: Constants.HotKey.folderKeyCombos)
                defaults.synchronize()
            }
        }
    }
}

// MARK: - Secure Menu
extension HotKeyServiceSpec {
    private static func secureHotKeySpecs() {
        describe("セキュアメニューのホットキーの保持") {
            let defaults = UserDefaults.standard
            func clearDefaults() {
                defaults.removeObject(forKey: Constants.HotKey.secureKeyCombo)
                defaults.removeObject(forKey: Constants.HotKey.secureKeyCodeMigrated)
                defaults.removeObject(forKey: Constants.HotKey.migrateNewKeyCombo)
            }
            /// アプリの起動に相当する（サービスは起動のたびに作り直される）
            func relaunch() -> HotKeyService {
                let service = HotKeyService()
                service.setupDefaultHotKeys()
                return service
            }

            beforeEach { clearDefaults() }
            afterEach { clearDefaults() }

            it("初回起動では既定の ⌘⇧. が割り当てられ、次の起動でも同じ") {
                expect(relaunch().secureKeyCombo?.QWERTYKeyCode) == 47
                let second = relaunch()
                expect(second.secureKeyCombo?.QWERTYKeyCode) == 47
                expect(second.secureKeyCombo?.modifiers) == 768
            }

            it("別のキーに変更すると、次の起動でも変更後のキーのまま") {
                let combo = KeyCombo(QWERTYKeyCode: 0, carbonModifiers: cmdKey)
                relaunch().change(with: .secure, keyCombo: combo)
                expect(relaunch().secureKeyCombo) == combo
            }

            it("解除すると、次の起動でも、その次の起動でも解除されたまま") {
                relaunch().change(with: .secure, keyCombo: nil)
                expect(relaunch().secureKeyCombo) == nil
                expect(relaunch().secureKeyCombo) == nil
            }

            it("解除後に割り当て直すと、次の起動でそのキーが使われる") {
                let service = relaunch()
                service.change(with: .secure, keyCombo: nil)
                let combo = KeyCombo(QWERTYKeyCode: 0, carbonModifiers: cmdKey)
                relaunch().change(with: .secure, keyCombo: combo)
                expect(relaunch().secureKeyCombo) == combo
            }

            it("旧デフォルト（keyCode 27）のままの版から上げると、一度だけ既定に置き換わる") {
                defaults.setArchiveData(KeyCombo(QWERTYKeyCode: 27, carbonModifiers: 768)!,
                                        forKey: Constants.HotKey.secureKeyCombo)
                expect(relaunch().secureKeyCombo?.QWERTYKeyCode) == 47
            }

            it("保存値が壊れて読めないときは、解除扱いにせず既定に戻す") {
                _ = relaunch()
                defaults.set(Data("broken".utf8), forKey: Constants.HotKey.secureKeyCombo)
                expect(relaunch().secureKeyCombo?.QWERTYKeyCode) == 47
            }
        }
    }
}

private extension UserDefaults {
    /// HotKeyService が保存した KeyCombo を、アプリと同じ許可クラス検査を通して読む
    func savedKeyCombo(forKey key: String) -> KeyCombo? {
        return unarchivedObject(forKey: key, allowedClasses: [KeyCombo.self]) as? KeyCombo
    }

    /// 旧版と同じ形（旧式 NSCoding の NSKeyedArchiver）で保存する
    func setArchiveData<T: NSCoding>(_ object: T, forKey key: String) {
        if let data = try? NSKeyedArchiver.archivedData(withRootObject: object, requiringSecureCoding: false) {
            set(data, forKey: key)
        }
    }
}
