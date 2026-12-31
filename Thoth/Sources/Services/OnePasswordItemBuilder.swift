//
//  OnePasswordItemBuilder.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Foundation

/// 1Password のアイテム 1 件を、フィールドの並びに読み替える（`OnePasswordImporter` から使う）
struct OnePasswordItemBuilder {

    private typealias Field = SecureMenuItem.Field
    private typealias JSON = OnePasswordImporter.JSON

    /// アイテムの中での並び順。よく使うものを上に置く
    private enum Group: Int {
        case credential, totp, url, section, note, reference
    }

    private(set) var attachments: [OnePasswordImporter.Attachment] = []
    private(set) var missingAttachmentCount = 0

    private let json: JSON
    private let source: OnePasswordImporter.Source
    private let context: OnePasswordImporter.Context
    private let details: JSON
    private let itemID: String
    private let title: String
    private let createdAt: Date
    private var fields: [(group: Group, field: Field)] = []
    private var usedKeys: [String: Int] = [:]
    /// パスワードの履歴を付ける相手
    private var passwordFieldID: String?

    init(json: OnePasswordImporter.JSON, source: OnePasswordImporter.Source,
         context: OnePasswordImporter.Context, itemID: String) {
        self.json = json
        self.source = source
        self.context = context
        details = json["details"] as? JSON ?? [:]
        self.itemID = itemID
        createdAt = (json["createdAt"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) } ?? Date()
        let category = Self.categoryName(OnePasswordImporter.text(json["categoryUuid"]))
        title = source.title.isEmpty ? category : source.title
    }

    mutating func build() -> SecureMenuItem {
        addLoginFields()
        addURLs()
        for case let section as JSON in details["sections"] as? [Any] ?? [] { addSection(section) }
        addNote(OnePasswordImporter.text(details["notesPlain"]))
        addFiles()
        addUnknownDetails()
        addOverview()
        addPasswordHistory()

        let ordered = fields.enumerated().sorted {
            ($0.element.group.rawValue, $0.offset) < ($1.element.group.rawValue, $1.offset)
        }
        return SecureMenuItem(itemID: itemID, title: title, fields: ordered.map(\.element.field))
    }

    // MARK: - Append

    /// フィールドを足す。空の値は足さない
    /// - Parameter key: アイテムの中での元の場所。ID を決めるのに使う
    @discardableResult
    private mutating func add(_ group: Group, key: String, label: String, value: String, isPassword: Bool = false,
                              kind: Field.Kind = .plain, isHidden: Bool = false) -> Field? {
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        // 1Password の番号は重なることがあるので、何番目かも混ぜる
        let count = usedKeys[key, default: 0]
        usedKeys[key] = count + 1
        var kind = kind
        if kind == .plain, value.contains(where: \.isNewline) { kind = isPassword ? .secretNote : .note }
        let field = Field(fieldID: OnePasswordImporter.stableID(itemID, key, String(count)), label: label, value: value,
                          isPassword: isPassword, kind: kind, isHiddenInPicker: isHidden, createdAt: createdAt)
        fields.append((group, field))
        return field
    }

    private mutating func addNote(_ note: String) {
        add(.note, key: "notes", label: L10n.secureFieldDefaultLabelNote, value: note, kind: .note)
    }

    // MARK: - Login

    private mutating func addLoginFields() {
        let loginFields = (details["loginFields"] as? [Any] ?? []).compactMap { $0 as? JSON }
        func designated(_ name: String) -> String {
            return loginFields.first { OnePasswordImporter.text($0["designation"]) == name }
                .map { OnePasswordImporter.text($0["value"]) } ?? ""
        }
        let username = designated("username")
        add(.credential, key: "username", label: L10n.onePasswordUsername, value: username)
        addPassword(designated("password"), key: "password")
        // 「パスワード」種別のアイテムは、フォームではなくここに値を持つ
        let password = OnePasswordImporter.text(details["password"])
        if password != designated("password") { addPassword(password, key: "details.password") }

        // Web フォームの残りの欄。貼り付けにはまず使わないので、選択パネルには出さない
        for field in loginFields {
            let designation = OnePasswordImporter.text(field["designation"])
            let value = OnePasswordImporter.text(field["value"])
            guard designation != "username" || value != username,
                  designation != "password" || value != designated("password") else { continue }
            let name = [field["name"], field["id"]].map(OnePasswordImporter.text).first { !$0.isEmpty }
            let type = OnePasswordImporter.text(field["fieldType"] ?? field["type"])
            add(.reference, key: "form.\(name ?? "")", label: name ?? L10n.secureFieldDefaultLabelText, value: value,
                isPassword: type == "P", isHidden: true)
        }
    }

    private mutating func addPassword(_ value: String, key: String) {
        let field = add(.credential, key: key, label: L10n.secureFieldDefaultLabelPassword, value: value, isPassword: true)
        if passwordFieldID == nil { passwordFieldID = field?.fieldID }
    }

    private mutating func addURLs() {
        let overview = source.overview
        var known = Set<String>()
        for case let entry as JSON in overview["urls"] as? [Any] ?? [] {
            let label = OnePasswordImporter.text(entry["label"])
            let url = OnePasswordImporter.text(entry["url"])
            known.insert(url)
            add(.url, key: "url", label: label.isEmpty ? L10n.secureFieldDefaultLabelURL : label, value: url, kind: .url)
        }
        let primary = OnePasswordImporter.text(overview["url"])
        guard !known.contains(primary) else { return }
        add(.url, key: "url.primary", label: L10n.secureFieldDefaultLabelURL, value: primary, kind: .url)
    }

    // MARK: - Sections

    private mutating func addSection(_ section: JSON) {
        let sectionTitle = OnePasswordImporter.text(section["title"]).trimmingCharacters(in: .whitespacesAndNewlines)
        let sectionKey = OnePasswordImporter.text(section["name"])
        for case let field as JSON in section["fields"] as? [Any] ?? [] {
            let identifier = OnePasswordImporter.text(field["id"])
            let name = OnePasswordImporter.text(field["title"]).trimmingCharacters(in: .whitespacesAndNewlines)
            let label: String
            switch (name.isEmpty, sectionTitle.isEmpty) {
            case (true, true):   label = identifier
            case (true, false):  label = sectionTitle
            case (false, true):  label = name
            case (false, false): label = "\(name) (\(sectionTitle))"
            }
            let place = Place(key: "section.\(sectionKey).\(identifier)", label: label,
                              isPassword: identifier == "password")
            // 値は { "種類": 中身 } の形。ふつうは 1 つだけ入っている
            if let values = field["value"] as? JSON {
                for type in values.keys.sorted() { addValue(values[type], type: type, at: place) }
            } else {
                addValue(field["value"], type: "string", at: place)
            }
        }
    }

    /// 値の置き場所
    private struct Place {
        let key: String
        let label: String
        /// アイテムの主となるパスワードか
        let isPassword: Bool
    }

    private mutating func addValue(_ value: Any?, type: String, at place: Place) {
        let text = OnePasswordImporter.text(value)
        switch type {
        case "totp":
            // コードを作れない値も、書き換えずに残す
            let isValid = TOTPService.isValid(text)
            add(isValid ? .totp : .section, key: place.key, label: place.label, value: text,
                isPassword: !isValid, kind: isValid ? .totp : .plain)
        case "concealed":
            let field = add(.section, key: place.key, label: place.label, value: text, isPassword: true)
            if place.isPassword, passwordFieldID == nil { passwordFieldID = field?.fieldID }
        case "creditCardNumber":
            add(.section, key: place.key, label: place.label, value: text, isPassword: true)
        case "string", "phone":
            add(.section, key: place.key, label: place.label, value: text)
        case "url":
            add(.section, key: place.key, label: place.label, value: text, kind: .url)
        case "monthYear":
            add(.section, key: place.key, label: place.label, value: Self.monthYearText(text))
        case "date":
            add(.section, key: place.key, label: place.label, value: Self.dateText(value), isHidden: true)
        case "menu", "gender", "creditCardType":
            add(.section, key: place.key, label: place.label, value: text, isHidden: true)
        case "reference":
            let title = context.titles[text] ?? ""
            add(.reference, key: place.key, label: place.label, value: title.isEmpty ? text : title, isHidden: true)
        default:
            addStructuredValue(value, type: type, at: place)
        }
    }

    /// 複数の値がまとまった種類と、知らない種類
    private mutating func addStructuredValue(_ value: Any?, type: String, at place: Place) {
        let object = value as? JSON ?? [:]
        func part(_ name: String) -> String { OnePasswordImporter.text(object[name]) }
        switch type {
        case "email":
            // 古い書き出しでは、文字列がそのまま入っている
            add(.section, key: place.key, label: place.label,
                value: object.isEmpty ? OnePasswordImporter.text(value) : part("email_address"))
            add(.reference, key: place.key + ".provider", label: "\(place.label) provider", value: part("provider"), isHidden: true)
        case "address":
            let cityLine = [part("city"), part("state"), part("zip")].filter { !$0.isEmpty }.joined(separator: " ")
            let lines = [part("street"), cityLine, part("country")].filter { !$0.isEmpty }
            add(.section, key: place.key, label: place.label, value: lines.joined(separator: "\n"), kind: .note)
        case "sshKey":
            addSSHKey(object, at: place)
        case "file":
            addAttachment(object, path: nil, at: place)
        default:
            addUnknown(value, key: place.key + "." + type, label: place.label)
        }
    }

    private mutating func addSSHKey(_ object: JSON, at place: Place) {
        let metadata = object["metadata"] as? JSON ?? [:]
        // 外側の privateKey は形式がそろっていないことがあるので、metadata のほうを優先する
        let privateKey = [metadata["privateKey"], object["privateKey"]].map(OnePasswordImporter.text).first { !$0.isEmpty }
        add(.section, key: place.key, label: place.label, value: privateKey ?? "", isPassword: true, kind: .secretNote)
        add(.section, key: place.key + ".public", label: "public key", value: OnePasswordImporter.text(metadata["publicKey"]))
        add(.section, key: place.key + ".fingerprint", label: "fingerprint",
            value: OnePasswordImporter.text(metadata["fingerprint"]), isHidden: true)
        let keyType = metadata["keyType"]
        if let keyType = keyType as? JSON {
            addUnknown(keyType, key: place.key + ".type", label: "key type")
        } else {
            add(.section, key: place.key + ".type", label: "key type", value: OnePasswordImporter.text(keyType), isHidden: true)
        }
    }

    // MARK: - Files

    private mutating func addFiles() {
        let place = Place(key: "file", label: L10n.onePasswordAttachment, isPassword: false)
        if let document = details["documentAttributes"] as? JSON { addAttachment(document, path: nil, at: place) }
        if let file = json["file"] as? JSON {
            addAttachment(file["attrs"] as? JSON ?? file, path: OnePasswordImporter.text(file["path"]), at: place)
        }
    }

    private mutating func addAttachment(_ attributes: JSON, path: String?, at place: Place) {
        let name = OnePasswordImporter.text(attributes["fileName"])
        let documentID = OnePasswordImporter.text(attributes["documentId"])
        let entry = context.files.first { file in
            if let path = path, !path.isEmpty, file.path == path || file.path == "files/" + path { return true }
            return !documentID.isEmpty && (file.path as NSString).lastPathComponent.hasPrefix(documentID)
        }
        guard !name.isEmpty || !documentID.isEmpty || entry != nil else { return }
        let displayName = name.isEmpty ? documentID : name
        // 書類アイテムは、同じファイルを 2 か所に書いていることがある
        if let entry = entry, attachments.contains(where: { $0.entry == entry }) { return }
        let key = "attachment.\(documentID)"
        if let entry = entry {
            let count = usedKeys[key, default: 0]
            usedKeys[key] = count + 1
            attachments.append(OnePasswordImporter.Attachment(
                itemID: itemID, fieldID: OnePasswordImporter.stableID(itemID, key, String(count)),
                fileName: displayName, entry: entry))
        } else {
            add(.reference, key: key, label: place.label, value: displayName, isHidden: true)
            missingAttachmentCount += 1
        }
    }

    // MARK: - Others

    /// 読み替えたもの、または情報を持たないもの（Web フォームの送信先など）
    private static let knownDetails: Set<String> = [
        "loginFields", "notesPlain", "sections", "passwordHistory", "documentAttributes", "password",
        "htmlForm", "htmlAction", "htmlMethod", "htmlName", "htmlID", "htmlId"
    ]

    private mutating func addUnknownDetails() {
        for key in details.keys.sorted() where !Self.knownDetails.contains(key) {
            addUnknown(details[key], key: "details.\(key)", label: key)
        }
    }

    /// 知らない種類の値。秘密かどうか分からないので伏せ字にする
    private mutating func addUnknown(_ value: Any?, key: String, label: String) {
        var text = OnePasswordImporter.text(value)
        if text.isEmpty, let value = value, JSONSerialization.isValidJSONObject(value),
           (value as? JSON)?.isEmpty != true, (value as? [Any])?.isEmpty != true,
           let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes]) {
            text = String(bytes: data, encoding: .utf8) ?? ""
        }
        add(.reference, key: key, label: label, value: text, isPassword: true, isHidden: true)
    }

    private mutating func addOverview() {
        let tags = (source.overview["tags"] as? [Any] ?? []).map(OnePasswordImporter.text).filter { !$0.isEmpty }
        add(.reference, key: "tags", label: L10n.onePasswordTags, value: tags.joined(separator: ", "), isHidden: true)
        let category = OnePasswordImporter.text(json["categoryUuid"])
        if category != "001" {
            add(.reference, key: "category", label: L10n.onePasswordCategory, value: Self.categoryName(category), isHidden: true)
        }
        if context.namesVaults {
            add(.reference, key: "vault", label: L10n.onePasswordVault, value: source.vaultName, isHidden: true)
        }
        if source.isArchived {
            add(.reference, key: "state", label: L10n.onePasswordState, value: L10n.onePasswordArchived, isHidden: true)
        }
    }

    private mutating func addPasswordHistory() {
        let entries = (details["passwordHistory"] as? [Any] ?? []).compactMap { entry -> SecureMenuItem.FieldHistoryEntry? in
            guard let entry = entry as? JSON else { return nil }
            let value = OnePasswordImporter.text(entry["value"])
            guard !value.isEmpty else { return nil }
            let time = (entry["time"] as? NSNumber)?.doubleValue ?? 0
            return SecureMenuItem.FieldHistoryEntry(value: value, replacedAt: Date(timeIntervalSince1970: time))
        }.sorted { $0.replacedAt < $1.replacedAt }
        guard !entries.isEmpty else { return }

        // Thoth の履歴は上限があり、次に値を変えたときに古いものから消える。収まらない分は別に残す
        let limit = SecureMenuService.maxFieldHistoryCount
        var remaining = entries
        if let index = fields.firstIndex(where: { $0.field.fieldID == passwordFieldID && $0.field.kind.retainsValueHistory }) {
            fields[index].field = fields[index].field.updating(history: Array(entries.suffix(limit)))
            remaining = entries.dropLast(limit)
        }
        let lines = remaining.map { "\(Self.dateFormatter.string(from: $0.replacedAt))  \($0.value)" }
        add(.reference, key: "passwordHistory", label: L10n.onePasswordPasswordHistory, value: lines.joined(separator: "\n"),
            isPassword: true, kind: .secretNote, isHidden: true)
    }

    // MARK: - Formatting

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        // 1Password の日付は UTC の時刻で入っている。端末の時間帯で読むと、誕生日などが 1 日ずれうる
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static func dateText(_ value: Any?) -> String {
        guard let seconds = (value as? NSNumber)?.doubleValue else { return OnePasswordImporter.text(value) }
        return dateFormatter.string(from: Date(timeIntervalSince1970: seconds))
    }

    /// `202712` → `2027-12`
    private static func monthYearText(_ text: String) -> String {
        guard text.count == 6, text.allSatisfy(\.isNumber) else { return text == "0" ? "" : text }
        return "\(text.prefix(4))-\(text.suffix(2))"
    }

    /// 1Password での種類の名前。画面の文言ではなく元のデータなので、訳さずに残す
    private static func categoryName(_ identifier: String) -> String {
        return categories[identifier] ?? "1Password \(identifier)"
    }

    private static let categories = [
        "001": "Login", "002": "Credit Card", "003": "Secure Note", "004": "Identity", "005": "Password",
        "006": "Document", "100": "Software License", "101": "Bank Account", "102": "Database",
        "103": "Driver License", "104": "Outdoor License", "105": "Membership", "106": "Passport",
        "107": "Reward Program", "108": "Social Security Number", "109": "Wireless Router", "110": "Server",
        "111": "Email Account", "112": "API Credential", "113": "Medical Record", "114": "SSH Key"
    ]
}
