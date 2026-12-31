import AppKit
import Nimble
import Quick
@testable import Thoth

// セキュア情報ウィンドウでの、添付ファイルの出し入れと設定のテスト

class SecureAttachmentFlowSpec: QuickSpec {

    private static let harness = AttachmentHarness()
    private static var controller: CPYSecureInfoSplitViewController!

    override class func spec() {
        beforeEach {
            harness.setUp()
            _ = harness.service.save([SecureMenuItem(itemID: "s1", title: "Bank", fields: [.init(fieldID: "t", label: "ID", value: "alice")]),
                                      SecureMenuItem(itemID: "s2", title: "Other")])
            controller = CPYSecureInfoSplitViewController()
            _ = controller.view
            controller.reloadItems()
            select("s1")
        }
        afterEach {
            controller = nil
            harness.tearDown()
        }

        attachSpecs()
        editSpecs()
        closeSpecs()
        settingsSpecs()
        promptSpecs()
    }

    // MARK: - Harness

    private static func select(_ itemID: String) {
        controller.editor.selectItem(itemID: itemID)
        controller.editor.beginEditing(itemID: itemID)
        controller.detailViewController.show(item: controller.editor.draft)
    }

    private static var saved: [SecureMenuItem.Field] { harness.service.loadAllItems().first?.attachmentFields ?? [] }
    private static var section: SecureAttachmentSectionView { controller.detailViewController.attachmentSection }

    private static func attach(_ name: String, _ content: String = "plain content", replacing fieldID: String? = nil) {
        controller.attachFiles([harness.original(name, content)], replacing: fieldID)
        expect(controller.pendingAttachments).toEventually(beEmpty(), timeout: .seconds(20))
    }

    // MARK: - Attach

    private static func attachSpecs() {
        describe("添付") {

            it("暗号化して保存し、行に出る。取り消すと外れ、やり直すと戻る") {
                attach("a.txt")
                expect(saved.map(\.label)) == ["a.txt"]
                expect(try saved[0].attachment.map(harness.store.open)) == Data("plain content".utf8)
                expect(section.rows.map(\.isFileAvailable)) == [true]
                // 添付ファイルは、ふつうのフィールドの行には出さない
                expect(controller.detailViewController.fieldRows.count) == 1
                controller.performUndo()
                expect(saved).to(beEmpty())
                controller.performRedo()
                expect(saved.count) == 1
                expect(section.rows.map(\.isFileAvailable)) == [true]
            }

            it("保存している間に始めた入力を巻き込まない") {
                controller.attachFiles([harness.original("a.txt")])
                controller.editor.updateTitle("")
                expect(controller.pendingAttachments).toEventually(beEmpty(), timeout: .seconds(20))
                expect(harness.service.loadAllItems()[0].title) == "Bank"
                expect(saved.count) == 1
                expect(controller.editor.draft?.title) == ""
                expect(controller.editor.isDirty) == true
            }

            it("別のアイテムを選んでも、始めたときのアイテムに付く") {
                controller.attachFiles([harness.original("a.txt")])
                select("s2")
                expect(controller.pendingAttachments).toEventually(beEmpty(), timeout: .seconds(20))
                expect(saved.count) == 1
                expect(section.rows).to(beEmpty())
            }

            it("保存できなかったものは理由を出し、ほかのファイルは続ける") {
                controller.attachFiles([harness.root, harness.original("a.txt")])
                expect(saved.count).toEventually(equal(1), timeout: .seconds(20))
                expect(controller.pendingAttachments.map(\.failure)) == [L10n.secureAttachmentNotRegularFile]
                expect(section.pendingRows.count) == 1
            }

            it("保存している間にアイテムが削除されたら、本体も残さない") {
                controller.attachFiles([harness.original("a.txt")])
                controller.deleteItem(controller.editor.items[0])
                expect(controller.pendingAttachments.first?.failure).toEventually(equal(L10n.secureAttachmentNotSaved), timeout: .seconds(20))
                expect(harness.fileNames.filter { $0 != SecureAttachmentStore.indexFileName }).to(beEmpty())
            }
        }
    }

    // MARK: - Edit

    private static func editSpecs() {
        describe("添付ファイルの編集") {

            it("名前とメモを変えて保存できる") {
                attach("a.txt")
                let row = section.rows[0]
                row.onRenamed?(row.field, "b.txt")
                row.onNoteEdited?(row.field, "契約書")
                row.onEditingEnded?()
                expect(saved.map(\.label)) == ["b.txt"]
                expect(saved[0].attachment?.note) == "契約書"
                expect(try saved[0].attachment.map(harness.store.open)) == Data("plain content".utf8)
            }

            it("差し替えると中身と名前が変わり、メモは残る。取り消すと前の中身に戻る") {
                attach("a.txt")
                let row = section.rows[0]
                row.onNoteEdited?(row.field, "memo")
                row.onEditingEnded?()
                attach("b.txt", "second", replacing: row.field.fieldID)
                expect(saved.map(\.label)) == ["b.txt"]
                expect(saved[0].attachment?.note) == "memo"
                expect(try saved[0].attachment.map(harness.store.open)) == Data("second".utf8)
                controller.performUndo()
                expect(try saved[0].attachment.map(harness.store.open)) == Data("plain content".utf8)
            }

            it("メモは Return で改行でき、行数に合わせて欄が伸びる") {
                attach("a.txt")
                let row = section.rows[0]
                let editor = NSTextView()
                expect(row.control(row.noteField, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:)))) == true
                expect(editor.string) == "\n"
                expect(row.control(row.nameField, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:)))) == false
                row.noteField.stringValue = "1"
                let single = row.noteField.intrinsicContentSize.height
                row.noteField.stringValue = "1\n2\n3"
                expect(row.noteField.intrinsicContentSize.height) > single * 2
                // 日本語の混ざった長いメモでも、最後の行まで描ける高さになる
                row.noteField.frame.size.width = 200
                row.noteField.stringValue = "原本は書庫の 2 段目にある。更新の期限が近づいたら担当者に連絡する。\nabc\n3 行目"
                let needed = row.noteField.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: 200, height: 10_000)).height ?? .infinity
                expect(row.noteField.intrinsicContentSize.height) >= needed
                row.onNoteEdited?(row.field, "1\n2\n3")
                row.onEditingEnded?()
                expect(saved[0].attachment?.note) == "1\n2\n3"
            }

            it("取り出す先は、ダウンロードフォルダから始まる") {
                expect(CPYSecureInfoSplitViewController.downloadsFolder?.lastPathComponent) == "Downloads"
            }

            it("取り出す先に同じ名前があれば、上書きせず番号を付ける") {
                attach("a.txt")
                let urls = CPYSecureInfoSplitViewController.destinations(for: saved + saved, in: harness.root).map(\.url.lastPathComponent)
                expect(urls) == ["a 2.txt", "a 3.txt"]
            }
        }
    }

    // MARK: - Close

    private static func closeSpecs() {
        describe("ウィンドウを閉じるとき") {

            it("使わなくなった本体だけをゴミ箱へ移し、一覧を書く") {
                attach("a.txt")
                attach("b.txt")
                guard let removed = saved.first, let kept = saved.last?.attachment else { return fail("not attached") }
                controller.removeField(removed)
                expect(harness.trashed).to(beEmpty())
                controller.finishAttachments()
                controller.attachmentQueue.waitUntilAllOperationsAreFinished()
                expect(harness.trashed) == [removed.attachment?.fileID]
                expect(harness.fileNames) == ["\(kept.fileID).enc", SecureAttachmentStore.indexFileName].sorted()
            }

            it("保存している間は閉じない。画面ロックのときは閉じる") {
                let window = NSWindow()
                expect(controller.windowShouldClose(window)) == true
                controller.pendingAttachments = [.init(id: UUID(), itemID: "s1", name: "a")]
                expect(controller.windowShouldClose(window)) == false
                controller.isClosingForSecurity = true
                expect(controller.windowShouldClose(window)) == true
            }

            it("保存されている内容を読めないときは、何も片付けない") {
                attach("a.txt")
                harness.service.deleteAllItems()
                controller.finishAttachments()
                expect(harness.trashed).to(beEmpty())
            }
        }
    }

    // MARK: - Settings

    private static func settingsSpecs() {
        describe("添付ファイルの設定") {

            func makeSettings() -> SecureInfoSettingsViewController {
                let settings = SecureInfoSettingsViewController(host: .init(
                    items: { controller.editor.items }, usedFileIDs: { controller.seenAttachmentFileIDs },
                    applyPassword: { controller.applyAttachmentPassword($0, items: $1) }, onFolderChanged: {}))
                _ = settings.view
                return settings
            }

            it("パスワードは伏せて出し、見せるボタンを押した間だけ出す") {
                attach("a.txt")
                let password = harness.service.attachmentPassword() ?? ""
                let settings = makeSettings()
                expect(settings.passwordField.stringValue).toNot(contain(password))
                expect(settings.passwordField.isSelectable) == false
                settings.togglePassword()
                expect(settings.passwordField.stringValue) == password
                settings.viewDidDisappear()
                expect(settings.passwordField.stringValue).toNot(contain(password))
            }

            it("まだパスワードが無ければ、表示とコピーを使えなくする") {
                let settings = makeSettings()
                expect([settings.showPasswordButton.isEnabled, settings.copyPasswordButton.isEnabled]) == [false, false]
                settings.togglePassword()
                expect(settings.isPasswordVisible) == false
            }

            it("新しいパスワードを保存すると、前の世代へは戻せない") {
                attach("a.txt")
                guard let output = try? harness.store.reencrypt(controller.editor.items, password: "new-password") else { return fail("failed") }
                expect(controller.applyAttachmentPassword("new-password", items: output.items)) == true
                expect(harness.service.attachmentPassword()) == "new-password"
                expect(saved[0].attachment?.password) == "new-password"
                expect(controller.undoStack.canUndo) == false
            }

            it("暗号化している間に内容が変わっていたら、上書きしない") {
                attach("a.txt")
                guard let output = try? harness.store.reencrypt(controller.editor.items, password: "new-password") else { return fail("failed") }
                // 画面を通さない保存（コピーした内容の登録など）が割り込んだ状態
                controller.isApplyingLocalChange = true
                _ = harness.service.save(SecureMenuItem(itemID: "s3", title: "Added"))
                controller.isApplyingLocalChange = false
                expect(controller.applyAttachmentPassword("new-password", items: output.items)) == false
                expect(harness.service.loadAllItems().map(\.itemID)) == ["s1", "s2", "s3"]
                expect(harness.service.attachmentPassword()) != "new-password"
            }

            it("移すものがあるときと、同期されるフォルダのときに確かめる") {
                typealias Plan = SecureInfoSettingsViewController.MovePlan
                expect(Plan(movable: 0, alreadyThere: 0, isSynced: false).needsConfirmation) == false
                expect(Plan(movable: 1, alreadyThere: 0, isSynced: false).needsConfirmation) == true
                expect(Plan(movable: 0, alreadyThere: 0, isSynced: true).needsConfirmation) == true
                expect(Plan(movable: 1, alreadyThere: 0, isSynced: false).offersSwitchOnly) == false
                expect(Plan(movable: 1, alreadyThere: 1, isSynced: false).offersSwitchOnly) == true
            }
        }
    }

    // MARK: - Prompt

    private static func promptSpecs() {
        describe("パスワードの変更の入力") {

            it("はじめは自動で作る。自分で決めるときは 2 回の入力がそろうまで進めない") {
                let prompt = SecureTransferPasswordPrompt(purpose: .attachments(count: 2))
                expect(prompt.chosenPassword.count) == 40
                expect(prompt.alert.buttons.first?.isEnabled) == true
                expect(prompt.passwordField.isEnabled) == false

                prompt.manualButton.performClick(nil)
                expect(prompt.isAutomatic) == false
                expect(prompt.alert.buttons.first?.isEnabled) == false
                func type(_ password: String, confirmation: String) {
                    prompt.passwordField.stringValue = password
                    prompt.confirmationField.stringValue = confirmation
                    prompt.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
                }
                type("Correct-Horse-Battery-1", confirmation: "Correct-Horse")
                expect(prompt.alert.buttons.first?.isEnabled) == false
                type("Correct-Horse-Battery-1", confirmation: "Correct-Horse-Battery-1")
                expect(prompt.alert.buttons.first?.isEnabled) == true
                expect(prompt.chosenPassword) == "Correct-Horse-Battery-1"
            }

            it("自分で決めるときは、20 文字以上で 4 種類の文字を求める") {
                func problem(_ password: String) -> String? {
                    return SecureTransferPasswordPrompt.problemMessage(for: .attachments(count: 0), password: password, confirmation: password)
                }
                expect(problem("Aa1!Aa1!Aa1!Aa1!Aa1")) == L10n.secureItemsPasswordTooShortFormat(20)
                expect(problem("Aa1!Aa1!Aa1!Aa1!Aa1!")) == nil
                for password in ["aa1!aa1!aa1!aa1!aa1!", "AA1!AA1!AA1!AA1!AA1!", "Aab!Aab!Aab!Aab!Aab!", "Aa1 Aa1 Aa1 Aa1 Aa1 "] {
                    expect(problem(password)) == L10n.secureAttachmentPasswordKinds
                }
            }
        }
    }
}
