import Foundation
import Nimble
import Quick
@testable import Thoth

// 1Password の書き出しファイル（1PUX）の読み替えのテスト。
// 値はすべて架空のもの。アイテム全体の扱い（並び順・ID・添付ファイルなど）は +Items.swift

class OnePasswordImporterSpec: QuickSpec {

    typealias Importer = OnePasswordImporter
    typealias Field = SecureMenuItem.Field

    override class func spec() {
        loginSpecs()
        valueSpecs()
        multilineSpecs()
        historySpecs()
        unknownSpecs()
        itemSpecs()
        attachmentSpecs()
        invalidFileSpecs()
        mergeSpecs()
    }

    // MARK: - Fixtures

    static func item(_ title: String = "Sample", uuid: String = "item1", category: String = "001",
                     details: [String: Any] = [:], overview: [String: Any] = [:],
                     extra: [String: Any] = [:]) -> [String: Any] {
        var json: [String: Any] = ["uuid": uuid, "categoryUuid": category, "state": "active", "favIndex": 0,
                                   "createdAt": 1_614_298_956, "updatedAt": 1_635_346_445, "details": details,
                                   "overview": overview.merging(["title": title]) { current, _ in current }]
        json.merge(extra) { _, new in new }
        return json
    }

    static func vault(_ items: [Any], uuid: String = "vault1", name: String = "Personal") -> [String: Any] {
        return ["attrs": ["uuid": uuid, "name": name, "avatar": "vaulticon.png"], "items": items]
    }

    static func archive(vaults: [Any], files: [String: Data] = [:]) throws -> ZipArchiveReader {
        let root: [String: Any] = ["accounts": [["attrs": ["uuid": "account1", "avatar": "profile.png"], "vaults": vaults]]]
        var contents = files
        contents["export.data"] = try JSONSerialization.data(withJSONObject: root)
        contents["export.attributes"] = Data("{\"version\":3}".utf8)
        return try ZipArchiveReader(data: makeZip(contents).unwrapped())
    }

    static func parse(_ items: [Any], files: [String: Data] = [:]) throws -> Importer.Result {
        return try Importer.parse(archive(vaults: [vault(items)], files: files))
    }

    /// 値を 1 つだけ持つアイテムのフィールド
    static func fields(value: Any, id: String = "f1", title: String = "Label", section: String = "") throws -> [Field] {
        let details = ["sections": [["title": section, "name": "s1", "fields": [["title": title, "id": id, "value": value]]]]]
        return try parse([item(details: details)]).items.first?.fields ?? []
    }

    // MARK: - Login

    private static func loginSpecs() {
        describe("ログイン情報") {

            let form: [[String: Any]] = [
                ["value": "alice@example.com", "name": "email", "fieldType": "E", "designation": "username"],
                ["value": "dummy-password", "name": "pass", "fieldType": "P", "designation": "password"],
                ["value": "tenant-a", "name": "tenant", "fieldType": "T"],
                ["value": "dummy-pin", "name": "pin", "fieldType": "P"],
                ["value": "", "name": "blank", "fieldType": "T"]
            ]

            it("ユーザ名・パスワード・URL を、貼り付けに使えるフィールドにする") {
                let overview: [String: Any] = ["url": "https://example.com", "urls": [
                    ["label": "", "url": "https://example.com"], ["label": "Admin", "url": "https://admin.example.com"]
                ]]
                let item = try? parse([Self.item(details: ["loginFields": form], overview: overview)]).items.first
                expect(item?.pickerFields.map(\.label)) == [L10n.onePasswordUsername, L10n.secureFieldDefaultLabelPassword,
                                                            L10n.secureFieldDefaultLabelURL, "Admin"]
                expect(item?.pickerFields.map(\.value)) == ["alice@example.com", "dummy-password",
                                                            "https://example.com", "https://admin.example.com"]
                expect(item?.pickerFields.map(\.isPassword)) == [false, true, false, false]
                expect(item?.pickerFields.map(\.kind)) == [.plain, .plain, .url, .url]
            }

            it("Web フォームの残りの欄は、セキュアメニューに出さずに残す") {
                let hidden = try? parse([Self.item(details: ["loginFields": form])]).items.first?.fields.filter(\.isHiddenInPicker)
                expect(hidden?.map(\.label)) == ["tenant", "pin"]
                expect(hidden?.map(\.isPassword)) == [false, true]
            }

            it("パスワード種別のアイテムの値を取り込む") {
                let item = try? parse([Self.item(category: "005", details: ["password": "dummy"])]).items.first
                expect(item?.fields.first?.value) == "dummy"
                expect(item?.fields.first?.isPassword) == true
            }
        }
    }

    // MARK: - Values

    private struct ValueCase {
        let value: [String: Any]
        let expected: String
        let kind: Field.Kind
        let masked: Bool
        let hidden: Bool

        init(_ value: [String: Any], _ expected: String, _ kind: Field.Kind, _ masked: Bool, _ hidden: Bool) {
            self.value = value
            self.expected = expected
            self.kind = kind
            self.masked = masked
            self.hidden = hidden
        }
    }

    private static func valueSpecs() {
        describe("フィールドの値の種類") {

            it("公開されている種類を、すべて読める形にする") {
                let cases: [ValueCase] = [
                    ValueCase(["string": "text"], "text", .plain, false, false),
                    ValueCase(["concealed": "1234"], "1234", .plain, true, false),
                    ValueCase(["phone": "000-0000"], "000-0000", .plain, false, false),
                    ValueCase(["url": "https://example.com"], "https://example.com", .url, false, false),
                    ValueCase(["creditCardNumber": "4111111111111111"], "4111111111111111", .plain, true, false),
                    ValueCase(["creditCardType": "visa"], "visa", .plain, false, true),
                    ValueCase(["monthYear": 202_712], "2027-12", .plain, false, false),
                    ValueCase(["date": 1_577_880_000], "2020-01-01", .plain, false, true),
                    ValueCase(["date": -1_577_880_000], "1920-01-01", .plain, false, true),
                    ValueCase(["menu": "savings"], "savings", .plain, false, true),
                    ValueCase(["gender": "female"], "female", .plain, false, true),
                    ValueCase(["email": "a@example.com"], "a@example.com", .plain, false, false),
                    ValueCase(["totp": "JBSWY3DPEHPK3PXP"], "JBSWY3DPEHPK3PXP", .totp, false, false),
                    ValueCase(["address": ["street": "1-2-3", "city": "Tokyo", "state": "", "zip": "100-0000", "country": "jp"]],
                              "1-2-3\nTokyo 100-0000\njp", .note, false, false)
                ]
                for example in cases {
                    let fields = try? Self.fields(value: example.value)
                    let name = example.value.keys.first ?? ""
                    expect(fields?.count).to(equal(1), description: name)
                    expect(fields?.first?.value).to(equal(example.expected), description: name)
                    expect(fields?.first?.kind).to(equal(example.kind), description: name)
                    expect(fields?.first?.isPassword).to(equal(example.masked), description: name)
                    expect(fields?.first?.isHiddenInPicker).to(equal(example.hidden), description: name)
                }
            }

            it("空の値と null は、フィールドにしない") {
                for value in [["string": ""], ["concealed": "  "], ["date": NSNull()], ["monthYear": 0], ["address": NSNull()]] as [[String: Any]] {
                    expect(try Self.fields(value: value)).to(beEmpty())
                }
            }

            it("メールアドレスとその提供元を分けて残す") {
                let fields = try? Self.fields(value: ["email": ["email_address": "a@example.com", "provider": "Example"]])
                expect(fields?.map(\.value)) == ["a@example.com", "Example"]
                expect(fields?.map(\.isHiddenInPicker)) == [false, true]
            }

            it("コードを作れない TOTP は、値を変えずに伏せ字で残す") {
                let uri = "otpauth://hotp/Example?secret=JBSWY3DPEHPK3PXP&counter=1"
                let field = try? Self.fields(value: ["totp": uri]).first
                expect(field?.value) == uri
                expect(field?.kind) == .plain
                expect(field?.isPassword) == true
            }

            it("セクション名をラベルに添える") {
                expect(try Self.fields(value: ["string": "x"], title: "PIN", section: "Bank").first?.label) == "PIN (Bank)"
                expect(try Self.fields(value: ["string": "x"], title: "", section: "Bank").first?.label) == "Bank"
            }

            it("関連するアイテムは、番号ではなく名前で残す") {
                let details = ["sections": [["title": "", "name": "s", "fields": [
                    ["title": "Related", "id": "r", "value": ["reference": "item2"]],
                    ["title": "Gone", "id": "g", "value": ["reference": "missing"]]
                ]]]]
                let items = try? parse([Self.item("A", details: details), Self.item("B", uuid: "item2")]).items
                expect(items?.first?.fields.map(\.value)) == ["B", "missing"]
            }
        }
    }

    // MARK: - Multiline

    private static func multilineSpecs() {
        describe("複数行の値") {

            it("メモは改行を保ったままメモにする") {
                let field = try? parse([Self.item(category: "003", details: ["notesPlain": "1 行目\r\n2 行目 🔑"])]).items.first?.fields.first
                expect(field?.kind) == .note
                expect(field?.value) == "1 行目\r\n2 行目 🔑"
            }

            it("SSH の鍵は、秘密鍵だけを伏せ字の複数行にする") {
                let key = "-----BEGIN PRIVATE KEY-----\ndummy\n-----END PRIVATE KEY-----"
                let fields = try? Self.fields(value: ["sshKey": ["privateKey": "other", "metadata": [
                    "privateKey": key, "publicKey": "ssh-ed25519 dummy", "fingerprint": "SHA256:dummy", "keyType": "ed25519"
                ]]])
                expect(fields?.map(\.value)) == [key, "ssh-ed25519 dummy", "SHA256:dummy", "ed25519"]
                expect(fields?.map(\.kind)) == [.secretNote, .plain, .plain, .plain]
                expect(fields?.map(\.isPassword)) == [true, false, false, false]
            }

            it("伏せ字の値に改行があれば、伏せ字のまま複数行にする") {
                expect(try Self.fields(value: ["concealed": "code1\ncode2"]).first?.kind) == .secretNote
                expect(try Self.fields(value: ["concealed": "code1\ncode2"]).first?.isPassword) == true
            }
        }
    }

    // MARK: - History / Unknown

    private static func historySpecs() {
        describe("パスワードの履歴") {

            func history(_ count: Int) -> [[String: Any]] {
                return (1...count).reversed().map { ["value": "old\($0)", "time": 1_500_000_000 + $0 * 86_400] }
            }
            let login = [["value": "now", "name": "p", "fieldType": "P", "designation": "password"]]

            it("パスワードの変更履歴として、古い順に取り込む") {
                let fields = try? parse([Self.item(details: ["loginFields": login, "passwordHistory": history(3)])]).items.first?.fields
                expect(fields?.count) == 1
                expect(fields?.first?.history.map(\.value)) == ["old1", "old2", "old3"]
            }

            it("上限を超えた分は、別のフィールドに残す") {
                let fields = try? parse([Self.item(details: ["loginFields": login, "passwordHistory": history(12)])]).items.first?.fields
                expect(fields?.first?.history.map(\.value)) == (3...12).map { "old\($0)" }
                expect(fields?.last?.label) == L10n.onePasswordPasswordHistory
                expect(fields?.last?.value) == "2017-07-15  old1\n2017-07-16  old2"
                expect(fields?.last?.isPassword) == true
            }

            it("今のパスワードが無くても、履歴を失わない") {
                let fields = try? parse([Self.item(details: ["passwordHistory": history(1)])]).items.first?.fields
                expect(fields?.map(\.value)) == ["2017-07-15  old1"]
            }
        }
    }

    private static func unknownSpecs() {
        describe("知らない種類の値") {

            it("伏せ字のフィールドとして、中身をそのまま残す") {
                let field = try? Self.fields(value: ["future": ["b": 1, "a": "x"]]).first
                expect(field?.value) == "{\"a\":\"x\",\"b\":1}"
                expect(field?.isPassword) == true
                expect(field?.isHiddenInPicker) == true
            }

            it("アイテムの詳細に知らない項目が増えても残す") {
                let fields = try? parse([Self.item(details: ["passkey": ["id": "dummy"], "empty": [String: Any](), "htmlMethod": "post"])]).items.first?.fields
                expect(fields?.map(\.label)) == ["passkey"]
                expect(fields?.map(\.value)) == ["{\"id\":\"dummy\"}"]
            }
        }
    }
}
