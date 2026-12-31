import Foundation
import Nimble
import Quick
@testable import Thoth

// 添付ファイルの情報の読み書き（モデル・Secure Enclave での保護・検索）のテスト

class SecureAttachmentSpec: QuickSpec {

    private typealias Field = SecureMenuItem.Field

    static func sample(_ note: String = "memo", password: String = "dummy-password") -> SecureAttachment {
        return SecureAttachment(fileID: UUID().uuidString, size: 1_234, updatedAt: Date(timeIntervalSince1970: 1_700_000_000),
                                note: note, password: password)
    }

    override class func spec() {
        modelSpecs()
        passwordSpecs()
        vaultSpecs()
        editorSpecs()
    }

    private static func json(_ value: some Encodable) throws -> [String: Any] {
        return try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? [String: Any] ?? [:]
    }

    // MARK: - Model

    private static func modelSpecs() {
        describe("添付ファイルのフィールド") {

            it("保存して読み直しても同じ内容になる") {
                let field = Field(fileName: "a.pdf", attachment: sample("メモ / \"x\""), createdAt: Date(timeIntervalSince1970: 1))
                let decoded = try? JSONDecoder().decode(Field.self, from: JSONEncoder().encode(field))
                expect(decoded) == field
                expect(decoded?.attachment?.note) == "メモ / \"x\""
            }

            it("旧版には伏せ字のテキストに見え、旧版で保存し直されても添付ファイルに戻る") {
                let field = Field(fileName: "a.pdf", attachment: sample())
                guard var old = try? json(field) else { return fail("encode failed") }
                expect(old["kind"] as? String) == "plain"
                expect(old["isPassword"] as? Bool) == true
                // 旧版が知らないキーは、旧版で保存すると消える
                old["contentKind"] = nil
                old["isHiddenInPicker"] = nil
                let decoded = try? JSONDecoder().decode(Field.self, from: JSONSerialization.data(withJSONObject: old))
                expect(decoded?.kind) == .attachment
                expect(decoded?.attachment) == field.attachment
            }

            it("保存先の外を指す名前は、添付ファイルとして扱わない") {
                let value = sample().value.replacingOccurrences(of: sample().fileID, with: "x")
                let outside = SecureAttachment.valuePrefix + #"{"fileID":"../../x","note":"","password":"p","size":1,"updatedAt":0}"#
                expect(SecureAttachment(value: outside)) == nil
                expect(SecureAttachment(value: value)) != nil
                expect(SecureAttachment(value: "text")) == nil
            }

            it("セキュアメニューに出ず、検索ではメモだけが当たる") {
                let field = Field(fileName: "a.pdf", attachment: sample("契約書", password: "secretpass"))
                let item = SecureMenuItem(title: "A", fields: [field])
                expect(field.kind.isVisibleInPicker) == false
                expect(field.searchableValue) == "契約書"
                expect(SecureItemSearch.filter([item], query: "契約").count) == 1
                expect(SecureItemSearch.filter([item], query: "secretpass")).to(beEmpty())
            }
        }
    }

    // MARK: - Password

    private static func passwordSpecs() {
        describe("添付ファイルのパスワード") {

            it("旧版で消えたときは、添付ファイルの控えから最も多いものを使う") {
                let items = ["a", "b", "b"].map { SecureMenuItem(title: "A", fields: [Field(fileName: "x", attachment: sample(password: $0))]) }
                expect(SecureUserData(items: items, attachmentPassword: "current").currentAttachmentPassword) == "current"
                expect(SecureUserData(items: items).currentAttachmentPassword) == "b"
                expect(SecureUserData().currentAttachmentPassword) == nil
            }

            it("自動で作るものは、4 種類の文字をすべて含む 40 文字で、毎回違う") {
                let passwords = (0..<20).map { _ in SecureMenuService.makeAttachmentPassword() }
                expect(Set(passwords).count) == 20
                expect(passwords.allSatisfy { $0.count == 40 && SecureMenuService.containsAllKinds($0) }) == true
                let characters = Set(SecureMenuService.attachmentPasswordCharacters.joined())
                expect(characters.count) == 90
                expect(passwords.allSatisfy { $0.allSatisfy(characters.contains) }) == true
            }

            it("1 度作ったら同じものを使い続け、アイテムの保存でも消えない") {
                let service = SecureMenuService(keychainService: "io.github.boyaki-machine.ThothTests.Attachment")
                service.deleteAllItems()
                defer { service.deleteAllItems() }
                expect(service.attachmentPassword()) == nil
                let password = service.ensureAttachmentPassword()
                expect(password) != nil
                expect(service.save(SecureMenuItem(itemID: "a", title: "A"))) == true
                expect(service.ensureAttachmentPassword()) == password
            }
        }
    }

    // MARK: - Vault

    private static func vaultSpecs() {
        describe("Secure Enclave での保護") {

            it("パスワードだけを包み、メモは開かずに探せる。開くと元に戻る") {
                let field = Field(fieldID: "f", fileName: "a.pdf", attachment: sample("契約書"))
                let data = SecureUserData(items: [SecureMenuItem(itemID: "i", title: "A", fields: [field])], attachmentPassword: "shared")
                guard let made = try? SecureVaultSpec.makeVault(data), let closed = try? made.session.openBody(made.vault),
                      let opened = try? made.session.openAll(made.vault) else { return fail("seal failed") }
                expect(closed.items[0].fields[0].attachment?.note) == "契約書"
                expect(closed.items[0].fields[0].attachment?.password) != "dummy-password"
                expect(closed.attachmentPassword) != "shared"
                expect(opened.items[0].fields[0].attachment) == field.attachment
                expect(opened.attachmentPassword) == "shared"
            }
        }
    }

    // MARK: - Editor

    private static func editorSpecs() {
        describe("編集中の並び") {

            it("足したフィールドは添付ファイルの手前に入り、添付ファイルの間へは動かせない") {
                let editor = SecureInfoEditor()
                editor.setItems([SecureMenuItem(itemID: "i", title: "A", fields: [
                    Field(fieldID: "x", fileName: "x", attachment: sample()), Field(fieldID: "t", label: "t", value: "1")
                ])])
                editor.beginEditing(itemID: "i")
                expect(editor.draft?.fields.map(\.fieldID)) == ["t", "x"]
                _ = editor.addField(kind: .plain, label: "new")
                expect(editor.draft?.fields.map(\.label)) == ["t", "new", "x"]
                expect(editor.moveField(fieldID: "t", toIndex: 2)) == false
            }

            it("別に保存した添付ファイルを、打ちかけの内容を残して取り込む") {
                let editor = SecureInfoEditor()
                var item = SecureMenuItem(itemID: "i", title: "A")
                editor.setItems([item])
                editor.beginEditing(itemID: "i")
                editor.updateTitle("typing")
                item.fields = [Field(fieldID: "x", fileName: "x", attachment: sample())]
                editor.applySaved(item, fieldID: "x")
                expect(editor.draft?.title) == "typing"
                expect(editor.draft?.attachmentFields.count) == 1
                expect(editor.isDirty) == true
            }
        }
    }
}
