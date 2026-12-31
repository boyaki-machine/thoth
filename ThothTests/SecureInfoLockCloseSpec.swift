import AppKit
import Nimble
import Quick
@testable import Thoth

// 画面ロック・スリープのときに、シートを開いたままでもセキュア情報ウィンドウを閉じるテスト

class SecureInfoLockCloseSpec: QuickSpec {

    private static let harness = AttachmentHarness()
    private static var controller: CPYSecureInfoSplitViewController!
    private static var window: NSWindow!

    private static var titles: [String] { harness.service.loadAllItems().map(\.title) }

    override class func spec() {
        beforeEach {
            harness.setUp()
            _ = harness.service.save([SecureMenuItem(itemID: "s1", title: "Bank", fields: [.init(fieldID: "t", label: "ID", value: "alice")])])
            controller = CPYSecureInfoSplitViewController()
            window = NSWindow(contentViewController: controller)
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.delegate = controller
            open()
        }
        afterEach {
            window.cancelSheets()
            harness.service.copyMatching = SecItemCopyMatching
            window.close()
            window = nil
            controller = nil
            harness.tearDown()
        }

        sheetSpecs()
        continuationSpecs()
        editSpecs()
        closingSpecs()
    }

    private static func open() {
        window.orderFront(nil)
        controller.reloadItems()
        controller.editor.selectItem(itemID: "s1")
        controller.editor.beginEditing(itemID: "s1")
    }

    private static func sheet(of parent: NSWindow?) -> NSWindow? {
        expect(parent?.attachedSheet).toEventuallyNot(beNil(), timeout: .seconds(10))
        return parent?.attachedSheet
    }

    private static func lockAndExpectClosed() {
        let sheets = sequence(first: window as NSWindow) { $0.attachedSheet }.dropFirst().map { $0 }
        expect(sheets).toNot(beEmpty())
        controller.closeForSecurity()
        expect(window.isVisible) == false
        expect(window.attachedSheet) == nil
        expect(sheets.filter(\.isVisible)).toEventually(beEmpty(), timeout: .seconds(5))
        // 閉じた後に、続きのシートも出ない
        expect(window.attachedSheet).toAlways(beNil(), until: .milliseconds(300))
        expect(window.isVisible) == false
        expect(titles) == ["Bank"]
    }

    // MARK: - Sheets

    private static func sheetSpecs() {
        describe("シートを開いたままの画面ロック") {

            it("書き出しのパスワード入力と、その上のパスワード生成を閉じる") {
                controller.presentExport()
                CPYPasswordGeneratorViewController().beginSheet(on: sheet(of: window) ?? window)
                expect(window.attachedSheet?.attachedSheet) != nil
                lockAndExpectClosed()
            }

            it("ファイルを選ぶパネルを閉じる") {
                controller.presentImport()
                expect(sheet(of: window)).to(beAKindOf(NSOpenPanel.self))
                lockAndExpectClosed()
            }

            it("ファイルを保存するパネルを、保存せずに閉じる") {
                var response: NSApplication.ModalResponse?
                NSSavePanel().beginSheetModal(for: window) { response = $0 }
                _ = sheet(of: window)
                lockAndExpectClosed()
                expect(response).toEventually(equal(.cancel))
            }

            it("TOTP の取り込みとパスワード生成を閉じる") {
                for present in [controller.presentTOTPImport, controller.presentPasswordGenerator] {
                    open()
                    present()
                    lockAndExpectClosed()
                    expect(controller.presentedViewControllers ?? []).to(beEmpty())
                }
            }

            it("設定と、その上のパスワードの変更を閉じる") {
                controller.presentSettings()
                guard let settings = controller.presentedViewControllers?.first as? SecureInfoSettingsViewController else { return fail("no settings") }
                settings.changePasswordButton.performClick(nil)
                expect(window.attachedSheet?.attachedSheet) != nil
                lockAndExpectClosed()
                expect(controller.presentedViewControllers ?? []).to(beEmpty())
            }

            it("回復キーの表示と入力を、続きへ進まずに閉じる") {
                var isContinued = false
                RecoveryKeyDisplayPrompt(recoveryKey: RecoveryKey()).present(for: window) { _ in isContinued = true }
                lockAndExpectClosed()
                open()
                let entry = RecoveryKeyEntryPrompt(purpose: .recover)
                entry.field.stringValue = RecoveryKey().text
                entry.present(for: window) { _ in isContinued = true }
                lockAndExpectClosed()
                expect(isContinued) == false
            }

            it("続けて出した知らせが控えていても、すべて閉じる") {
                NSAlert.showNotice(message: "1", informative: "", for: window)
                NSAlert.showNotice(message: "2", informative: "", for: window)
                lockAndExpectClosed()
            }
        }
    }

    // MARK: - Continuations

    private static func continuationSpecs() {
        describe("画面ロックで閉じた後の続きの処理") {

            it("削除の確認を閉じても、アイテムを削除しない") {
                controller.confirmDeleteSelectedItem()
                lockAndExpectClosed()
            }

            it("1Password の読み取り中に閉じたら、開き直しても取り込みを始めない") {
                typealias Fixture = OnePasswordImporterSpec
                let root: [String: Any] = ["accounts": [["attrs": ["uuid": "a"], "vaults": [Fixture.vault([Fixture.item("New")])]]]]
                guard let json = try? JSONSerialization.data(withJSONObject: root),
                      let data = makeZip(["export.data": json, "export.attributes": Data("{\"version\":3}".utf8)]) else { return fail("zip failed") }
                controller.onePasswordImportFlow.present(data)
                controller.closeForSecurity()
                expect(window.isVisible) == false
                open()
                expect(titles).toNever(contain("New"), until: .seconds(1))
                expect(window.attachedSheet) == nil
                // 閉じなければ取り込まれること（上の確認が空振りしていないこと）
                controller.onePasswordImportFlow.present(data)
                expect(titles).toEventually(equal(["Bank", "New"]), timeout: .seconds(10))
            }
        }
    }

    // MARK: - Edits

    private static func editSpecs() {
        describe("画面ロックのときの編集内容") {

            it("シートを開いていても保存してから閉じる") {
                controller.editor.updateField(fieldID: "t", value: "bob")
                controller.presentPasswordGenerator()
                controller.closeForSecurity()
                expect(window.isVisible) == false
                expect(harness.service.loadAllItems().first?.fields.first?.value) == "bob"
            }

            it("タイトルが空で知らせが出ていても、元のタイトルに戻してほかの編集を保存する") {
                controller.editor.updateField(fieldID: "t", value: "bob")
                controller.editor.updateTitle(" ")
                expect(controller.commitIfNeeded()) == false
                expect(harness.service.loadAllItems().first?.fields.first?.value) == "alice"
                lockAndExpectClosed()
                expect(harness.service.loadAllItems().first?.fields.first?.value) == "bob"
            }

            it("保存に失敗したら、編集内容を失わないように、理由を出してウィンドウを残す") {
                controller.editor.updateField(fieldID: "t", value: "bob")
                controller.presentPasswordGenerator()
                harness.service.copyMatching = { _, _ in errSecInteractionNotAllowed }
                controller.closeForSecurity()
                expect(window.isVisible) == true
                expect(controller.presentedViewControllers ?? []).to(beEmpty())
                expect(window.attachedSheet) != nil
                expect(controller.editor.draft?.fields.first?.value) == "bob"
            }
        }
    }

    // MARK: - Closing

    private static func closingSpecs() {
        describe("保存できない編集を残したまま閉じる・終了する") {

            beforeEach { controller.editor.updateField(fieldID: "t", value: "bob") }

            func rejectSaving() {
                harness.service.copyMatching = { _, _ in errSecInteractionNotAllowed }
            }

            it("保存できれば、確かめずに閉じる") {
                expect(controller.windowShouldClose(window)) == true
                expect(harness.service.loadAllItems().first?.fields.first?.value) == "bob"
            }

            it("閉じずに確かめ、破棄を選んだときだけ閉じる") {
                rejectSaving()
                window.performClose(nil)
                expect(window.isVisible) == true
                expect(controller.editor.draft?.fields.first?.value) == "bob"
                guard let sheet = window.attachedSheet else { return fail("no alert") }
                window.endSheet(sheet, returnCode: .alertFirstButtonReturn)
                expect(window.attachedSheet).toEventually(beNil())
                expect(window.isVisible) == true

                window.performClose(nil)
                guard let second = window.attachedSheet else { return fail("no alert") }
                window.endSheet(second, returnCode: .alertSecondButtonReturn)
                expect(window.isVisible).toEventually(beFalse())
            }

            it("終了の前にも確かめ、取りやめると編集が残る") {
                rejectSaving()
                expect(controller.shouldTerminate { _ in .alertFirstButtonReturn }) == false
                expect(controller.editor.draft?.fields.first?.value) == "bob"
                expect(controller.shouldTerminate { _ in .alertSecondButtonReturn }) == true
                expect(controller.editor.draft) == nil
            }

            it("添付ファイルを保存している間は終了しない") {
                controller.pendingAttachments = [.init(id: UUID(), itemID: "s1", name: "a")]
                expect(controller.shouldTerminate { _ in .alertSecondButtonReturn }) == false
            }

            it("アイテムの削除に失敗したら、打ちかけの編集を残す") {
                guard let item = controller.editor.selectedItem else { return fail("no selection") }
                rejectSaving()
                controller.deleteItem(item)
                expect(controller.editor.draft?.fields.first?.value) == "bob"
                window.cancelSheets()
                harness.service.copyMatching = SecItemCopyMatching
                _ = harness.service.loadAllItems()
                controller.deleteItem(item)
                expect(titles).to(beEmpty())
                expect(controller.commitIfNeeded()) == true
                expect(titles).to(beEmpty())
            }
        }
    }
}
