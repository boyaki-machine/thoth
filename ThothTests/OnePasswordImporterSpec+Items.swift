import Foundation
import Nimble
import Quick
@testable import Thoth

// アイテム全体の扱い・添付ファイル・壊れたファイル・取り込み直しのテスト（OnePasswordImporterSpec から呼ぶ）
extension OnePasswordImporterSpec {

    // MARK: - Items

    static func itemSpecs() {
        describe("アイテム") {

            it("お気に入り・通常・アーカイブ済みの順に、名前順で並べる") {
                let items = try? parse([
                    item("Old", uuid: "1", extra: ["state": "archived"]), item("B", uuid: "2"), item("a", uuid: "3"),
                    item("Z", uuid: "4", extra: ["favIndex": 1])
                ]).items
                expect(items?.map(\.title)) == ["Z", "a", "B", "Old"]
                expect(items?.last?.fields.map(\.value)) == [L10n.onePasswordArchived]
            }

            it("タグと種類を、セキュアメニューに出さずに残す") {
                let fields = try? parse([item(category: "002", overview: ["tags": ["bank", "home"]])]).items.first?.fields
                expect(fields?.map(\.value)) == ["bank, home", "Credit Card"]
                expect(fields?.allSatisfy(\.isHiddenInPicker)) == true
            }

            it("保管庫が複数あるときだけ、保管庫の名前を残す") {
                let vaults = [vault([item("A")], uuid: "v1", name: "Personal"), vault([item("B")], uuid: "v2", name: "Work")]
                let items = try? Importer.parse(archive(vaults: vaults)).items
                expect(items?.map { $0.fields.map(\.value) }) == [["Personal"], ["Work"]]
                // 番号は保管庫の中でしか一意でない。同じ番号でも別のアイテムとして扱う
                expect(Set(items?.map(\.itemID) ?? []).count) == 2
                expect(try parse([item("A")]).items.first?.fields).to(beEmpty())
            }

            it("同じファイルを読み直しても、アイテムとフィールドの ID が変わらない") {
                let details: [String: Any] = ["notesPlain": "memo", "password": "dummy"]
                let first = try? parse([item(details: details)]).items
                let second = try? parse([item("Renamed", details: details)]).items
                expect(first?.first?.itemID) == second?.first?.itemID
                expect(first?.first?.fields.map(\.fieldID)) == second?.first?.fields.map(\.fieldID)
            }

            it("番号が重なっていても、アイテムとフィールドの ID は重ならない") {
                let field = ["title": "X", "id": "same", "value": ["string": "x"]] as [String: Any]
                let details = ["sections": [["title": "", "name": "s", "fields": [field, field]]]]
                let items = try? parse([item("A", uuid: "", details: details), item("B", uuid: "", details: details)]).items
                expect(Set(items?.map(\.itemID) ?? []).count) == 2
                expect(Set(items?.flatMap { $0.fields.map(\.fieldID) } ?? []).count) == 4
            }

            it("形の崩れたアイテムは数え、残りを取り込む") {
                let result = try? parse(["broken", NSNull(), item("A")])
                expect(result?.items.map(\.title)) == ["A"]
                expect(result?.unreadableItemCount) == 2
            }

            it("名前の無いアイテムには、種類の名前を付ける") {
                expect(try parse([item("", category: "110")]).items.first?.title) == "Server"
            }
        }
    }

    // MARK: - Attachments

    static func attachmentSpecs() {
        describe("添付ファイル") {

            let document = ["documentAttributes": ["fileName": "Passport.png", "documentId": "doc1", "decryptedSize": 3]]

            it("書類・フィールドの添付・アイテムの添付を、アイテムに結び付ける") {
                let details: [String: Any] = ["sections": [["title": "", "name": "s", "fields": [
                    ["title": "Scan", "id": "f", "value": ["file": ["fileName": "a.pdf", "documentId": "doc2"]]]
                ]]]]
                let file = ["file": ["attrs": ["fileName": "b.txt", "documentId": "doc3"], "path": "files/doc3___b.txt"]]
                let result = try? parse([item("A", uuid: "1", category: "006", details: document),
                                         item("B", uuid: "2", details: details, extra: file)],
                                        files: ["files/doc1___Passport.png": Data([1, 2, 3]), "files/doc2___a.pdf": Data([4]),
                                                "files/doc3___b.txt": Data([5])])
                expect(result?.attachments.map(\.fileName)) == ["Passport.png", "a.pdf", "b.txt"]
                expect(result?.attachments.map(\.itemID)) == [result?.items[0].itemID, result?.items[1].itemID, result?.items[1].itemID]
                // 本体があるものは添付欄に入るので、名前だけのフィールドは作らない
                expect(result?.items[0].fields.map(\.label)) == [L10n.onePasswordCategory]
                expect(Set(result?.attachments.map(\.fieldID) ?? []).count) == 3
                expect(result?.missingAttachmentCount) == 0
            }

            it("本体が入っていなければ、名前を残して数える") {
                let result = try? parse([item(category: "006", details: document)])
                expect(result?.items.first?.fields.first?.value) == "Passport.png"
                expect(result?.missingAttachmentCount) == 1
                expect(result?.attachments).to(beEmpty())
            }

            it("どのアイテムにも結び付かないファイルも失わない。アイコンは取り込まない") {
                let result = try? parse([item(overview: ["icons": "icon1"])],
                                        files: ["files/lost___memo.txt": Data([1]), "files/icon1___x.png": Data([2]),
                                                "files/vaulticon.png": Data([3]), "files/profile.png": Data([4])])
                expect(result?.attachments.map(\.fileName)) == ["memo.txt"]
                expect(result?.items.last?.title) == L10n.onePasswordAttachmentsFolder
                expect(result?.attachments.first?.itemID) == result?.items.last?.itemID
            }
        }
    }

    // MARK: - Invalid

    static func invalidFileSpecs() {
        describe("1PUX でないファイル") {

            it("中身が無い・JSON でない・形が違うときはエラーにする") {
                for files in [["other.txt": Data("x".utf8)], ["export.data": Data("not json".utf8)], ["export.data": Data("[]".utf8)]] {
                    guard let zip = makeZip(files), let archive = try? ZipArchiveReader(data: zip) else { return fail("zip failed") }
                    expect { try Importer.parse(archive) }.to(throwError(Importer.ImportError.invalidFile))
                }
            }

            it("Thoth の書き出しファイルを 1PUX と取り違えない") {
                expect(Importer.isExportFile(Data("{}".utf8))) == false
                expect(Importer.isExportFile(Data("CLPYENC".utf8))) == false
                expect(makeZip(["export.data": Data()]).map(Importer.isExportFile)) == true
            }
        }
    }

    // MARK: - Merge

    static func mergeSpecs() {
        describe("取り込み済みのアイテムの更新") {

            func field(_ id: String, _ value: String, hidden: Bool = false, history: [String] = []) -> Field {
                return Field(fieldID: id, label: id, value: value, isHiddenInPicker: hidden, history: history.enumerated().map {
                    SecureMenuItem.FieldHistoryEntry(value: $0.element, replacedAt: Date(timeIntervalSince1970: Double($0.offset)))
                })
            }

            it("値を更新し、Thoth で足したフィールド・表示の設定・履歴を残す") {
                let existing = SecureMenuItem(itemID: "i", title: "Old", fields: [
                    field("mine", "added in Thoth"), field("id", "old", hidden: true, history: ["older"])
                ])
                let incoming = SecureMenuItem(itemID: "i", title: "New", fields: [field("id", "new"), field("added", "x")])
                let merged = Importer.merged(incoming, into: existing)
                expect(merged.title) == "New"
                expect(merged.fields.map(\.value)) == ["new", "x", "added in Thoth"]
                expect(merged.fields.map(\.isHiddenInPicker)) == [true, false, false]
                expect(merged.fields[0].history.map(\.value)) == ["older"]
            }

            it("更新しないを選ぶと、取り込み済みのものには触れない") {
                let existing = SecureMenuItem(itemID: "i", title: "Old")
                let items = [SecureMenuItem(itemID: "i", title: "New"), SecureMenuItem(itemID: "j", title: "Added")]
                expect(OnePasswordImportFlow.items(items, existing: ["i": existing], updatesExisting: false).map(\.title)) == ["Added"]
                expect(OnePasswordImportFlow.items(items, existing: ["i": existing], updatesExisting: true).map(\.title)) == ["New", "Added"]
            }
        }
    }
}
