import Cocoa
import Nimble
import Quick
@testable import Thoth

// 選択パネルとセキュア情報ウィンドウでの、開いた鍵と値の扱い（SecureVaultServiceSpec から呼ぶ）
extension SecureVaultServiceSpec {

    // MARK: - Picker

    static func pickerSpecs() {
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

    // MARK: - Window

    static func windowSpecs() {
        describe("セキュア情報ウィンドウ") {

            func withWindow(_ body: (CPYSecureInfoSplitViewController) -> Void) {
                AppEnvironment.push(environment: Environment(secureMenuService: service))
                defer { AppEnvironment.popLast() }
                let controller = CPYSecureInfoSplitViewController()
                _ = controller.view
                controller.reloadItems()
                body(controller)
            }

            it("開いている間は、認証の猶予が過ぎても編集を保存できる。閉じると鍵を手放す") {
                turnOn()
                withWindow { controller in
                    service.graceVaultSession = nil
                    expire(service)
                    controller.editor.beginEditing(itemID: "i1")
                    controller.editor.updateField(fieldID: "f-pw", value: "edited-late")
                    expect(controller.commitIfNeeded()) == true
                    let field = controller.vaultSession.flatMap { session in
                        service.currentVault().flatMap { try? session.openAll($0) }
                    }?.items.first?.fields.first { $0.fieldID == "f-pw" }
                    expect(field?.value) == "edited-late"

                    controller.viewWillDisappear()
                    expect(controller.vaultSession == nil) == true
                    expect(service.sharedVaultSession == nil) == true
                }
            }

            it("この Mac の鍵で開けないときは読み取り専用にし、回復の入口だけを残す") {
                turnOn()
                macKeys.replaceKey()
                service.invalidateAuthentication()
                authenticate()
                withWindow { controller in
                    expect(controller.editor.isReadOnly) == true
                    expect(controller.allowsTransfer) == false
                    expect(controller.allowsVault) == true
                }
            }

            it("Secure Enclave が無く、オフのままなら、設定を開けない") {
                macKeys.isAvailable = false
                withWindow { expect($0.allowsVault) == false }
            }
        }
    }
}
