import Foundation
import Nimble
import Quick
@testable import Thoth

// 1Password の添付ファイルの保存と、取り込んだアイテムの保存・結果の知らせのテスト

class OnePasswordImportFlowSpec: QuickSpec {

    private typealias Store = OnePasswordAttachmentStore
    private typealias Fixture = OnePasswordImporterSpec

    override class func spec() {
        storeSpecs()
        nameSpecs()
        summarySpecs()
        saveSpecs()
        windowSpecs()
    }

    // MARK: - Attachments

    private static func storeSpecs() {
        describe("添付ファイルの保存") {

            let password = "correct horse battery"
            var parent: URL!

            beforeEach {
                parent = FileManager.default.temporaryDirectory.appendingPathComponent("thoth-1p-\(UUID().uuidString)", isDirectory: true)
                try? FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
            }
            afterEach { try? FileManager.default.removeItem(at: parent) }

            func contents(of folder: URL) -> [String] {
                return ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
            }

            it("暗号化して本人だけが読める権限で保存し、同じパスワードで元に戻る") {
                let plain = Data("plain attachment content".utf8)
                guard let archive = try? Fixture.archive(vaults: [], files: ["files/a___a.txt": plain]),
                      let attachments = try? OnePasswordImporter.parse(archive).attachments,
                      let folder = try? Store.save(attachments, from: archive, into: parent, folderName: "Files", password: password) else {
                    return fail("save failed")
                }
                expect(contents(of: folder)) == ["a.txt.enc"]
                let url = folder.appendingPathComponent("a.txt.enc")
                guard let sealed = try? Data(contentsOf: url) else { return fail("no file") }
                expect(sealed.range(of: plain)) == nil
                expect(try CryptoService().openData(sealed, password: password)) == plain
                expect((try? FileManager.default.attributesOfItem(atPath: url.path))?[.posixPermissions] as? Int) == 0o600
            }

            it("同じ名前のフォルダがあれば、混ぜずに別のフォルダを作る") {
                guard let archive = try? Fixture.archive(vaults: []) else { return fail("zip failed") }
                let folders = (0..<2).map { _ in try? Store.save([], from: archive, into: parent, folderName: "Files", password: password) }
                expect(folders.map { $0?.lastPathComponent }) == ["Files", "Files 2"]
            }

            it("途中で失敗したら、作ったフォルダを残さない") {
                guard let archive = try? Fixture.archive(vaults: [], files: ["files/a___a.txt": Data([1])]),
                      let attachments = try? OnePasswordImporter.parse(archive).attachments,
                      let other = try? Fixture.archive(vaults: []) else { return fail("zip failed") }
                // 別の ZIP を渡して、読み取りに失敗させる
                expect { try Store.save(attachments + attachments, from: other, into: parent, folderName: "Files", password: password) }
                    .to(throwError())
                expect(contents(of: parent)).to(beEmpty())
            }
        }
    }

    private static func nameSpecs() {
        describe("添付ファイルの保存名") {

            it("別の場所を指す名前や使えない文字を無くす") {
                var used = Set<String>()
                expect(Store.uniqueName(for: "../../etc/passwd", used: &used)) == "_.._etc_passwd.enc"
                expect(Store.uniqueName(for: ".hidden", used: &used)) == "hidden.enc"
                expect(Store.uniqueName(for: "a:b\n.txt", used: &used)) == "a_b_.txt.enc"
                expect(Store.uniqueName(for: "..", used: &used)) == "attachment.enc"
            }

            it("大文字と小文字だけが違う名前にも番号を付ける") {
                var used = Set<String>()
                expect(["a.png", "A.png", "a.png"].map { Store.uniqueName(for: $0, used: &used) })
                    == ["a.png.enc", "A 2.png.enc", "a 3.png.enc"]
            }

            it("長い名前は、拡張子を残して文字の途中で切らずに縮める") {
                var used = Set<String>()
                let name = Store.uniqueName(for: String(repeating: "あ👨‍👩‍👧", count: 100) + ".png", used: &used)
                expect(name.utf8.count) <= 180
                expect(name).to(endWith(".png.enc"))
                expect(name).toNot(contain("\u{FFFD}"))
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

            it("添付ファイルを保存しなかったときは、そのことを伝える") {
                guard var plan = try? plan(files: ["files/a___a.txt": Data([1])]) else { return fail("no plan") }
                expect(OnePasswordImportFlow.summary(of: plan, saved: true)).to(contain(L10n.onePasswordSkippedAttachmentsFormat(1)))
                plan.savedAttachments = (1, URL(fileURLWithPath: "/dummy/Files"))
                expect(OnePasswordImportFlow.summary(of: plan, saved: true)).to(contain(L10n.onePasswordSavedAttachmentsFormat(1, "Files")))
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
