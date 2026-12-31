import Foundation
import Nimble
import Quick
@testable import Thoth

/// 強化した保護をオンにしたときの、キーチェーンの読み書き。テスト専用のサービス名を使う
class SecureVaultServiceSpec: QuickSpec {

    private typealias Storage = SecureMenuServiceSpec

    private static var macKeys: SoftwareMacKeys!
    private static var service: SecureMenuService!
    private static let sample = SecureVaultSpec.sample

    override class func spec() {
        beforeEach {
            removeEntries()
            macKeys = SoftwareMacKeys()
            service = makeService()
            _ = service.save(sample.items)
            service.saveCryptoPassword("fingerprint-password")
        }
        afterEach {
            removeEntries()
        }

        turnOnSpecs()
        editingSpecs()
        sessionSpecs()
        turnOffSpecs()
        recoverySpecs()
        pickerSpecs()
    }

    private static func removeEntries() {
        Storage.removeAllEntriesDirectly()
        Storage.removeEntryDirectly(account: SecureMenuService.stagedVaultKey)
    }

    private static func makeService() -> SecureMenuService {
        return SecureMenuService(keychainService: Storage.testKeychainService, macKeys: macKeys)
    }

    private static var raw: Data? { Storage.rawEntryData(account: "user-data") }

    /// 認証した直後の状態にする
    private static func authenticate(_ target: SecureMenuService? = nil) {
        (target ?? service).lastAuthenticatedDate = Date()
    }

    private static func expire(_ target: SecureMenuService) {
        target.lastAuthenticatedDate = Date(timeIntervalSinceNow: -SecureMenuService.authenticationGracePeriod - 1)
    }

    @discardableResult
    private static func turnOn(_ key: RecoveryKey = RecoveryKey()) -> RecoveryKey {
        authenticate()
        expect { try service.enableVault(recoveryKey: key) } == true
        return key
    }

    // MARK: - Turn on

    private static func turnOnSpecs() {
        describe("保護をオンにする") {

            it("保存形式が変わり、起動し直しても中身がすべて元のまま読める") {
                let before = service.loadAllItems()
                turnOn()
                expect(raw.map(SecureVault.isVault)) == true
                expect(service.isVaultEnabled) == true

                let relaunched = makeService()
                authenticate(relaunched)
                expect(relaunched.loadAllItems()) == before
                expect(relaunched.isKeychainAccessDenied) == false
                expect(relaunched.loadCryptoPassword()) == "fingerprint-password"
            }

            it("試し書きと、平文で残っていた旧形式のエントリを消す") {
                Storage.addLegacyEntry(account: "all-items", data: Data("[]".utf8))
                Storage.addLegacyEntry(account: "crypto-password", data: Data("pw".utf8))
                turnOn()
                for account in ["all-items", "crypto-password", SecureMenuService.stagedVaultKey] {
                    expect(Storage.legacyEntryExists(account: account)).to(beFalse(), description: account)
                }
            }

            it("1 件も無い状態からでもオンにできる") {
                removeEntries()
                turnOn()
                expect(service.loadAllItems()).to(beEmpty())
                expect(service.isKeychainAccessDenied) == false
                expect(service.save(sample.items)) == true
                expect(service.loadAllItems().count) == 1
            }

            it("Mac の鍵で開けると確かめられなければ、元のまま変えない") {
                let before = raw
                macKeys.isUsable = false
                authenticate()
                expect { try service.enableVault(recoveryKey: RecoveryKey()) }.to(throwError())
                expect(raw) == before
                expect(Storage.legacyEntryExists(account: SecureMenuService.stagedVaultKey)) == false
            }

            it("認証していなければ、何も変えない") {
                let before = raw
                expect { try service.enableVault(recoveryKey: RecoveryKey()) }
                    .to(throwError(SecureVault.VaultError.authenticationRequired))
                expect(raw) == before
            }

            it("今のデータを読めなければ、何も変えない") {
                Storage.addLegacyEntry(account: "user-data", data: Data("broken".utf8))
                authenticate()
                expect { try service.enableVault(recoveryKey: RecoveryKey()) }
                    .to(throwError(SecureMenuService.VaultChangeError.unreadable))
                expect(raw) == Data("broken".utf8)
            }
        }
    }

    // MARK: - Editing

    private static func editingSpecs() {
        describe("保護がオンの間の読み書き") {

            it("保存しても保護した形式のままで、変更履歴も残る") {
                turnOn()
                guard var item = service.loadAllItems().first else { return fail("no items") }
                item.fields = item.fields.map { $0.fieldID == "f-pw" ? $0.updating(value: "masked-value-2") : $0 }
                expect(service.save(item)) == true

                expect(raw.map(SecureVault.isVault)) == true
                let field = service.loadAllItems().first?.fields.first { $0.fieldID == "f-pw" }
                expect(field?.value) == "masked-value-2"
                expect(field?.history.map(\.value)) == ["old-masked-value", "masked-value-1"]
                expect(service.loadCryptoPassword()) == "fingerprint-password"
            }

            it("指紋パスワードの有無を、認証の前に答えられる") {
                turnOn()
                let relaunched = makeService()
                expect(relaunched.hasCryptoPassword()) == true
                expect(macKeys.unwrapCount) == 1  // オンにするときの確認だけ
                service.deleteCryptoPassword()
                expect(relaunched.hasCryptoPassword()) == false
            }

            // 平文の JSON で上書きすると、保護が黙って外れるうえ、読めていない中身を失う
            it("認証していなければ、読めず、書き込みも断る") {
                turnOn()
                let before = raw
                let relaunched = makeService()
                expect(relaunched.loadAllItems()).to(beEmpty())
                expect(relaunched.isKeychainAccessDenied) == true
                expect(relaunched.needsRecoveryKey) == false
                expect(relaunched.save(SecureMenuItem(title: "new"))) == false
                expect(relaunched.saveCryptoPassword("new")) == false
                expect(relaunched.deleteAllItems()) == false
                expect(raw) == before
            }
        }
    }

    // MARK: - Session

    private static func sessionSpecs() {
        describe("開いた鍵の寿命") {

            it("認証 1 回につき、Mac の鍵を使うのは 1 回だけ") {
                turnOn()
                let relaunched = makeService()
                authenticate(relaunched)
                let before = macKeys.unwrapCount
                _ = relaunched.loadAllItems()
                _ = relaunched.loadCryptoPassword()
                _ = relaunched.save(SecureMenuItem(title: "new"))
                expect(macKeys.unwrapCount) == before + 1
            }

            // セキュア情報ウィンドウは、30 秒を過ぎても開いている間は保存できる
            it("持っている間は猶予が過ぎても保存でき、手放すと開けなくなる") {
                turnOn()
                var held = service.holdVaultSession()
                expect(held) != nil
                service.invalidateAuthentication()
                expire(service)
                expect(service.save(SecureMenuItem(title: "while open"))) == true
                expect(service.loadAllItems().count) == 2

                held = nil
                expect(service.sharedVaultSession) == nil
                expect(service.loadAllItems()).to(beEmpty())
                expect(service.isKeychainAccessDenied) == true
            }

            it("猶予が過ぎたら、使われなくても手放す") {
                turnOn()
                let relaunched = makeService()
                relaunched.lastAuthenticatedDate = Date(timeIntervalSinceNow: 0.3 - SecureMenuService.authenticationGracePeriod)
                _ = relaunched.loadAllItems()
                // 鍵そのものを渡すと、待っている間 Nimble が持ち続けて解放されない
                expect(relaunched.sharedVaultSession == nil) == false
                expect(relaunched.sharedVaultSession == nil).toEventually(beTrue(), timeout: .seconds(3))
            }

            it("猶予の途中で認証し直したら、新しい猶予まで残す") {
                turnOn()
                let relaunched = makeService()
                relaunched.lastAuthenticatedDate = Date(timeIntervalSinceNow: 0.2 - SecureMenuService.authenticationGracePeriod)
                _ = relaunched.loadAllItems()
                authenticate(relaunched)
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.6))
                expect(relaunched.sharedVaultSession) != nil
            }
        }
    }

    // MARK: - Turn off

    private static func turnOffSpecs() {
        describe("保護をオフにする") {

            it("旧版でも読める元の形式に戻り、中身は変わらない") {
                let before = service.loadAllItems()
                turnOn()
                expect { try service.disableVault() }.notTo(throwError())
                let decoded = raw.flatMap { try? JSONDecoder().decode(SecureUserData.self, from: $0) }
                expect(decoded?.items) == before
                expect(decoded?.cryptoPassword) == "fingerprint-password"
                expect(service.isVaultEnabled) == false
                expect(service.holdVaultSession()) == nil
            }

            it("認証していなければ、何も変えない") {
                turnOn()
                let before = raw
                expect { try makeService().disableVault() }.to(throwError(SecureMenuService.VaultChangeError.unreadable))
                expect(raw) == before
            }
        }
    }

    // MARK: - Recovery

    private static func recoverySpecs() {
        describe("回復キー") {

            it("この Mac の鍵で開けないと分かり、回復キーで開き直すと、次から鍵だけで開ける") {
                let before = service.loadAllItems()
                let key = turnOn()
                macKeys.replaceKey()  // 別の Mac に移した状態

                let moved = makeService()
                authenticate(moved)
                expect(moved.loadAllItems()).to(beEmpty())
                expect(moved.needsRecoveryKey) == true
                expect(moved.save(SecureMenuItem(title: "new"))) == false

                expect { try moved.recoverVault(with: key) } == true
                expect(moved.loadAllItems()) == before
                expect(moved.needsRecoveryKey) == false

                let relaunched = makeService()
                authenticate(relaunched)
                expect(relaunched.loadAllItems()) == before
                expect(relaunched.isCurrentRecoveryKey(key)) == true
            }

            it("違う回復キーでは、何も変えない") {
                turnOn()
                macKeys.replaceKey()
                let before = raw
                let moved = makeService()
                authenticate(moved)
                expect { try moved.recoverVault(with: RecoveryKey()) }
                    .to(throwError(SecureVault.VaultError.wrongRecoveryKey))
                expect(raw) == before
            }

            it("Secure Enclave の無い Mac では、開いて元の形式に戻す") {
                let before = service.loadAllItems()
                let key = turnOn()
                macKeys.isAvailable = false
                macKeys.isUsable = false
                let moved = makeService()
                authenticate(moved)
                expect { try moved.recoverVault(with: key) } == false
                expect(moved.isVaultEnabled) == false
                expect(moved.loadAllItems()) == before
            }

            it("作り直すと、前の回復キーは使えなくなる") {
                let old = turnOn()
                let new = turnOn()
                expect(service.isCurrentRecoveryKey(old)) == false
                expect(service.isCurrentRecoveryKey(new)) == true
                expect(service.loadAllItems()) == sample.items
            }
        }
    }

    // MARK: - Picker

    private static func pickerSpecs() {
        describe("選択パネル") {

            func makePanel(_ opener: SecureValueOpener) -> CPYSecurePickerPanel {
                return CPYSecurePickerPanel(items: service.loadItems(opensValues: false),
                                            context: SecureSelectionContext(), valueOpener: opener)
            }

            func select(_ fieldID: String, in panel: CPYSecurePickerPanel) -> [SecureFieldSelection] {
                var selections = [SecureFieldSelection]()
                panel.onSelect = { selections.append($0) }
                panel.selectFirstSelectable()
                let sub = CPYSecureSubPanel(valueOpener: panel.valueOpener)
                let fields = panel.allItems[0].pickerFields
                sub.setFields(fields)
                panel.subPanel = sub
                panel.confirmField(at: fields.firstIndex { $0.fieldID == fieldID } ?? -1)
                panel.close()
                return selections
            }

            it("暗号文のまま受け取り、選んだ値だけを開いて渡す") {
                turnOn()
                let panel = makePanel(SecureValueOpener(session: service.holdVaultSession()))
                let fields = panel.allItems[0].fields
                expect(fields.filter { SecureVaultSession.isSealed($0.value) }.map(\.fieldID)) == ["f-pw", "f-totp"]
                expect(select("f-pw", in: panel).map(\.fieldValue)) == ["masked-value-1"]
                expect(select("f-totp", in: panel).map(\.fieldValue)) == [SecureVaultSpec.totpSecret]
            }

            it("開けない値は渡さない（暗号文を貼り付けない）") {
                turnOn()
                let other = SecureVaultSpec.makeVault()?.session
                expect(select("f-pw", in: makePanel(SecureValueOpener(session: other)))).to(beEmpty())
            }

            it("保護がオフなら、これまでどおり渡す") {
                let panel = makePanel(SecureValueOpener(session: service.holdVaultSession()))
                expect(select("f-pw", in: panel).map(\.fieldValue)) == ["masked-value-1"]
            }
        }
    }
}
