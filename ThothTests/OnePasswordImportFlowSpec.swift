import Foundation
import Nimble
import Quick
@testable import Thoth

// 1Password の添付ファイルの保存と、取り込んだアイテムの保存・結果の知らせのテスト

class OnePasswordImportFlowSpec: QuickSpec {

    private typealias Fixture = OnePasswordImporterSpec

    override class func spec() {
        attachmentSpecs()
        summarySpecs()
        saveSpecs()
        windowSpecs()
    }

    // MARK: - Attachments

    private static func attachmentSpecs() {
        describe("添付ファイルの保存") {

            let harness = AttachmentHarness()
            beforeEach { harness.setUp() }
            afterEach { harness.tearDown() }

            let source: [String: Any] = ["documentAttributes": ["fileName": "a.txt", "documentId": "a", "decryptedSize": 2]]

            func plan() throws -> OnePasswordImportFlow.Plan {
                let archive = try Fixture.archive(vaults: [Fixture.vault([Fixture.item("Doc", category: "006", details: source)])],
                                                  files: ["files/a___a.txt": Data("hi".utf8)])
                let result = try OnePasswordImporter.parse(archive)
                return .init(archive: archive, result: result, items: result.items)
            }

            it("アイテムの添付欄に入り、取り込み直してもメモを残して重複しない") {
                guard let plan = try? plan(),
                      let saved = try? OnePasswordImportFlow.save(plan.attachments(notIn: harness.store), from: plan.archive,
                                                                  to: harness.store, password: "dummy-password") else { return fail("save failed") }
                var items = OnePasswordImporter.attaching(saved, to: plan.items)
                expect(items[0].attachmentFields.map(\.label)) == ["a.txt"]
                expect(try items[0].attachmentFields[0].attachment.map(harness.store.open)) == Data("hi".utf8)

                guard let index = items[0].fields.firstIndex(where: { $0.kind == .attachment }),
                      var attachment = items[0].fields[index].attachment else { return fail("no attachment") }
                attachment.note = "memo"
                items[0].fields[index] = items[0].fields[index].updating(value: attachment.value)
                let again = OnePasswordImporter.attaching(saved, to: items)
                expect(again[0].attachmentFields.count) == 1
                expect(again[0].attachmentFields[0].attachment?.note) == "memo"
            }

            it("途中で失敗したら、書いたファイルを残さない") {
                guard let plan = try? plan(), let other = try? Fixture.archive(vaults: []) else { return fail("zip failed") }
                expect { try OnePasswordImportFlow.save(plan.result.attachments, from: other, to: harness.store, password: "dummy-password") }
                    .to(throwError())
                expect(harness.fileNames).to(beEmpty())
            }
        }
    }

    // MARK: - Summary

    private static func summarySpecs() {
        describe("取り込みの結果") {

            func plan(files: [String: Data] = [:]) throws -> OnePasswordImportFlow.Plan {
                let archive = try Fixture.archive(vaults: [Fixture.vault([Fixture.item()])], files: files)
                let result = try OnePasswordImporter.parse(archive)
                return OnePasswordImportFlow.Plan(archive: archive, result: result, items: result.items)
            }

            it("取り込めなかったものがあれば、数を伝える") {
                var result = OnePasswordImporter.Result()
                result.missingAttachmentCount = 2
                result.unreadableItemCount = 3
                guard let base = try? plan() else { return fail("no plan") }
                let text = OnePasswordImportFlow.summary(of: .init(archive: base.archive, result: result, items: base.items), saved: true)
                expect(text).to(contain(L10n.importedSecureItemsFormat(1)))
                expect(text).to(contain(L10n.onePasswordMissingAttachmentsFormat(2)))
                expect(text).to(contain(L10n.onePasswordUnreadableItemsFormat(3)))
                expect(text).to(contain(L10n.onePasswordDeleteExportFile))
            }

            it("保存した添付ファイルの数と、パスキーが含まれないことを伝える") {
                guard var plan = try? plan() else { return fail("no plan") }
                plan.savedAttachmentCount = 4
                let text = OnePasswordImportFlow.summary(of: plan, saved: true)
                expect(text).to(contain(L10n.onePasswordSavedAttachmentsFormat(4)))
                expect(text).to(contain(L10n.onePasswordPasskeysNotIncluded))
            }

            it("保存に失敗したときは、元のファイルを消すように案内しない") {
                guard let plan = try? plan() else { return fail("no plan") }
                let text = OnePasswordImportFlow.summary(of: plan, saved: false)
                expect(text).to(contain(L10n.secureInfoSaveFailed))
                expect(text).toNot(contain(L10n.onePasswordDeleteExportFile))
            }
        }
    }

    // MARK: - Window

    private static func windowSpecs() {
        describe("セキュア情報ウィンドウからの取り込み") {

            var service: SecureMenuService!
            var controller: CPYSecureInfoSplitViewController!

            beforeEach {
                service = SecureMenuService(keychainService: "io.github.boyaki-machine.ThothTests.OnePasswordImport")
                service.deleteAllItems()
                AppEnvironment.push(environment: Environment(secureMenuService: service))
                _ = service.save(SecureMenuItem(itemID: "mine", title: "Mine", fields: [
                    SecureMenuItem.Field(fieldID: "m1", label: "TOTP", value: "JBSWY3DPEHPK3PXP", kind: .totp)
                ]))
                controller = CPYSecureInfoSplitViewController()
                _ = controller.view
                controller.reloadItems()
            }
            afterEach {
                service.deleteAllItems()
                AppEnvironment.popLast()
            }

            it("元からあるアイテムを変えずに追加し、取り消すと元に戻る") {
                let before = service.loadAllItems()
                guard let items = try? Fixture.parse([Fixture.item("A", details: ["password": "dummy"])]).items else { return fail("parse failed") }
                expect(controller.applyOnePasswordImport(items)) == true
                expect(service.loadAllItems().map(\.title)) == ["Mine", "A"]
                expect(service.loadAllItems().first) == before.first
                controller.performUndo()
                expect(service.loadAllItems()) == before
            }
        }
    }

    // MARK: - Save

    private static func saveSpecs() {
        describe("取り込んだアイテムの保存") {

            var service: SecureMenuService!

            beforeEach {
                service = SecureMenuService(keychainService: "io.github.boyaki-machine.ThothTests.OnePasswordImport")
                service.deleteAllItems()
            }
            afterEach { service.deleteAllItems() }

            it("1000 件でも、キーチェーンに保存して同じ内容を読み直せる") {
                let sources = (0..<1_000).map { index in
                    Fixture.item("Item \(index)", uuid: "u\(index)", details: [
                        "loginFields": [["value": "dummy\(index)", "name": "p", "fieldType": "P", "designation": "password"]],
                        "notesPlain": String(repeating: "メモ", count: 200)
                    ])
                }
                guard let items = try? Fixture.parse(sources).items else { return fail("parse failed") }
                expect(SecureItemsTransfer.apply(items: items, cryptoPassword: nil, using: service)) == true
                let saved = service.loadAllItems()
                expect(saved.count) == 1_000
                expect(SecureItemsTransfer.contains(items, in: saved)) == true
                expect(saved.map(\.title)) == items.map(\.title)
            }

            it("値の違いや欠けたアイテムを見逃さない") {
                let item = SecureMenuItem(itemID: "i", title: "A", fields: [SecureMenuItem.Field(fieldID: "f", label: "x", value: "1")])
                var changed = item
                changed.fields[0] = item.fields[0].updating(value: "2")
                expect(SecureItemsTransfer.contains([item], in: [item])) == true
                expect(SecureItemsTransfer.contains([item], in: [changed])) == false
                expect(SecureItemsTransfer.contains([item], in: [])) == false
            }
        }
    }
}
