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

    // MARK: - Preferences

    static func preferenceSpecs() {
        describe("環境設定「セキュア情報」") {

            func withPane(_ body: (CPYSecureInfoPreferenceViewController) -> Void) {
                AppEnvironment.push(environment: Environment(secureMenuService: service))
                defer { AppEnvironment.popLast() }
                let pane = CPYSecureInfoPreferenceViewController()
                _ = pane.view
                body(pane)
            }

            it("オフのときはスイッチだけを、オンのときは回復キーの操作も使える") {
                withPane { pane in
                    expect(pane.protectionSwitch.state) == .off
                    expect(pane.protectionSwitch.isEnabled) == true
                    expect(pane.checkButton.isEnabled) == false
                    expect(pane.renewButton.isEnabled) == false
                    turnOn()
                    pane.reloadControls()
                    expect(pane.protectionSwitch.state) == .on
                    expect(pane.checkButton.isEnabled) == true
                    expect(pane.renewButton.isEnabled) == true
                }
            }

            // 認証なしで開ける画面なので、表示しただけで鍵を使わない
            it("表示しても、認証も鍵も使わない") {
                turnOn()
                service.invalidateAuthentication()
                let before = macKeys.unwrapCount
                withPane { expect($0.protectionSwitch.state) == .on }
                expect(macKeys.unwrapCount) == before
                expect(service.sharedVaultSession == nil) == true
            }

            it("Secure Enclave が無い Mac では、オンにできない。オンのまま使えなくなったらオフにはできる") {
                macKeys.isAvailable = false
                withPane { expect($0.protectionSwitch.isEnabled) == false }
                macKeys.isAvailable = true
                turnOn()
                macKeys.isAvailable = false
                withPane { pane in
                    expect(pane.protectionSwitch.isEnabled) == true
                    expect(pane.renewButton.isEnabled) == false
                }
            }

            it("スイッチを押しただけでは、表示も保存内容も変わらない") {
                withPane { pane in
                    let before = raw
                    pane.protectionSwitch.performClick(nil)
                    expect(pane.protectionSwitch.state) == .off
                    expect(raw) == before
                }
            }

            it("目印が実際の形式と違っていたら、中身を変えずに目印だけを直す") {
                turnOn()
                let before = raw
                _ = before.map { service.writeEntry(account: "user-data", label: "Thoth Secure User Data", data: $0) }
                withPane { pane in
                    expect(pane.protectionSwitch.state) == .off
                    pane.protectionSwitch.performClick(nil)
                    expect(pane.protectionSwitch.state) == .on
                }
                expect(raw) == before
            }

            it("表示用の目印は、オン・オフと保存に合わせて変わる") {
                expect(service.isVaultMarked) == false
                turnOn()
                expect(service.isVaultMarked) == true
                _ = service.save(SecureMenuItem(title: "new"))
                expect(service.isVaultMarked) == true
                expect { try service.disableVault() }.notTo(throwError())
                expect(service.isVaultMarked) == false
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

            it("この Mac の鍵で開けないときは、読み取り専用にする") {
                turnOn()
                macKeys.replaceKey()
                service.invalidateAuthentication()
                authenticate()
                withWindow { controller in
                    expect(controller.editor.isReadOnly) == true
                    expect(controller.allowsTransfer) == false
                }
            }

            // 開いたまま環境設定で切り替えると、古い鍵では保存できなくなる
            it("編集の途中で保護がオンになっても、そのまま保存できる") {
                withWindow { controller in
                    controller.editor.beginEditing(itemID: "i1")
                    controller.editor.updateField(fieldID: "f-pw", value: "typed-before")
                    turnOn()
                    controller.applyExternalChangeIfNeeded()
                    expect(controller.vaultSession == nil) == false
                    expect(controller.editor.isDirty) == true
                    service.graceVaultSession = nil
                    expire(service)
                    expect(controller.commitIfNeeded()) == true
                    expect(raw.map(SecureVault.isVault)) == true
                    expect(service.loadAllItems().first?.fields.first { $0.fieldID == "f-pw" }?.value) == "typed-before"
                }
            }
        }
    }
}
