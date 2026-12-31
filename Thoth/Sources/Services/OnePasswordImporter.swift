//
//  OnePasswordImporter.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import CryptoKit
import Foundation

/// 1Password の書き出しファイル（1PUX）を、セキュアアイテムに読み替える。UI を持たない。
///
/// 形式: https://support.1password.com/1pux-format/
///
/// **読めないものを黙って捨てない。** 知らない種類の値は、伏せ字のフィールドとしてそのまま残す。
/// 貼り付けに使わない情報（タグ、日付、ファイル名など）は、選択パネルに出さない印を付けて取り込む。
/// フィールドごとの読み替えは `OnePasswordItemBuilder`
enum OnePasswordImporter {

    static let fileExtension = "1pux"

    enum ImportError: LocalizedError {
        /// 1PUX として読めない
        case invalidFile

        var errorDescription: String? { L10n.onePasswordInvalidFile }
    }

    /// アイテムに付いているファイル
    struct Attachment: Equatable {
        /// 付いていたアイテム
        let itemID: String
        /// 添付欄に入れるフィールドの ID
        let fieldID: String
        let fileName: String
        /// ZIP の中の項目
        let entry: ZipArchiveReader.Entry
    }

    struct Result {
        var items: [SecureMenuItem] = []
        var attachments: [Attachment] = []
        /// 名前だけが書かれていて、本体がファイルに入っていなかった添付ファイルの数
        var missingAttachmentCount = 0
        /// 形が崩れていて読めなかったアイテムの数
        var unreadableItemCount = 0
    }

    // MARK: - Parse

    static func isExportFile(_ data: Data) -> Bool {
        return ZipArchiveReader.isArchive(data)
    }

    static func parse(_ archive: ZipArchiveReader) throws -> Result {
        guard let entry = archive.entries.first(where: { $0.path == "export.data" }),
              let data = try? archive.read(entry),
              let root = try? JSONSerialization.jsonObject(with: data) as? JSON,
              let accounts = root["accounts"] as? [Any] else { throw ImportError.invalidFile }

        let sources = accounts.flatMap(sources(inAccount:))
        let context = Context(files: archive.entries.filter { $0.path.hasPrefix("files/") && !$0.path.hasSuffix("/") },
                              titles: titles(of: sources),
                              namesVaults: Set(sources.map(\.vaultID)).count > 1)
        var result = Result()
        var usedFiles = Set<String>()
        var usedIDs: [String: Int] = [:]
        for source in sorted(sources) {
            guard let json = source.json else { result.unreadableItemCount += 1; continue }
            // 番号が欠けていたり重なっていたりしても、別のアイテムを上書きしないように分ける
            let baseID = stableID(source.accountID, source.vaultID, source.uuid)
            let count = usedIDs[baseID, default: 0]
            usedIDs[baseID] = count + 1
            var builder = OnePasswordItemBuilder(json: json, source: source, context: context,
                                                 itemID: count == 0 ? baseID : stableID(baseID, String(count)))
            result.items.append(builder.build())
            result.missingAttachmentCount += builder.missingAttachmentCount
            result.attachments += builder.attachments
            usedFiles.formUnion(builder.attachments.map(\.entry.path))
        }
        let unlinked = unlinkedFiles(in: context.files, used: usedFiles, icons: iconNames(accounts, sources))
        if !unlinked.isEmpty {
            result.items.append(SecureMenuItem(itemID: unlinkedItemID, title: L10n.onePasswordAttachmentsFolder))
            result.attachments += unlinked
        }
        return result
    }

    // MARK: - Sources

    typealias JSON = [String: Any]

    /// 読み替える前のアイテムと、置かれていた場所
    struct Source {
        let accountID: String
        let vaultID: String
        let vaultName: String
        /// 形が崩れていたら nil
        let json: JSON?

        var overview: JSON { json?["overview"] as? JSON ?? [:] }
        var uuid: String { OnePasswordImporter.text(json?["uuid"]) }
        var title: String { OnePasswordImporter.text(overview["title"]).trimmingCharacters(in: .whitespacesAndNewlines) }
        var isArchived: Bool { OnePasswordImporter.text(json?["state"]) == "archived" }
        var isFavorite: Bool { (json?["favIndex"] as? NSNumber)?.intValue ?? 0 > 0 }
    }

    /// アイテムの読み替えに共通して使うもの
    struct Context {
        let files: [ZipArchiveReader.Entry]
        /// 「関連するアイテム」の番号から名前を引く表
        let titles: [String: String]
        /// 保管庫が複数あるので、どれに入っていたかを残すか
        let namesVaults: Bool
    }

    private static func sources(inAccount account: Any) -> [Source] {
        guard let account = account as? JSON else { return [] }
        let accountID = text((account["attrs"] as? JSON)?["uuid"])
        return (account["vaults"] as? [Any] ?? []).flatMap { vault -> [Source] in
            guard let vault = vault as? JSON else { return [] }
            let attributes = vault["attrs"] as? JSON ?? [:]
            return (vault["items"] as? [Any] ?? []).map { item in
                // 古い書き出しでは、アイテムが "item" で 1 段包まれている
                let json = (item as? JSON).map { $0["item"] as? JSON ?? $0 }
                return Source(accountID: accountID, vaultID: text(attributes["uuid"]), vaultName: text(attributes["name"]),
                              json: json?["overview"] is JSON || json?["details"] is JSON ? json : nil)
            }
        }
    }

    private static func titles(of sources: [Source]) -> [String: String] {
        return Dictionary(sources.map { ($0.uuid, $0.title) }, uniquingKeysWith: { first, _ in first })
    }

    /// お気に入り → 通常 → アーカイブ済みの順に、それぞれ名前順で並べる
    private static func sorted(_ sources: [Source]) -> [Source] {
        func rank(_ source: Source) -> Int { source.isArchived ? 2 : (source.isFavorite ? 0 : 1) }
        return sources.sorted {
            if rank($0) != rank($1) { return rank($0) < rank($1) }
            return $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
    }

    // MARK: - Files

    /// アイコンの画像（アイテム・保管庫・アカウント）は、情報ではないので取り込まない
    private static func iconNames(_ accounts: [Any], _ sources: [Source]) -> Set<String> {
        var names = sources.map { text($0.overview["icons"]) }
        for case let account as JSON in accounts {
            names.append(text((account["attrs"] as? JSON)?["avatar"]))
            for case let vault as JSON in account["vaults"] as? [Any] ?? [] {
                names.append(text((vault["attrs"] as? JSON)?["avatar"]))
            }
        }
        return Set(names.filter { !$0.isEmpty })
    }

    /// たどれなかったファイルをまとめて付けるアイテム
    private static let unlinkedItemID = stableID("unlinked files")

    /// どのアイテムからもたどれなかったファイル。形式が変わっていても失わないように、専用のアイテムに付ける
    private static func unlinkedFiles(in files: [ZipArchiveReader.Entry], used: Set<String>,
                                      icons: Set<String>) -> [Attachment] {
        return files.filter { file in
            let name = (file.path as NSString).lastPathComponent
            return !used.contains(file.path) && !icons.contains { name.hasPrefix($0) }
        }.map { file in
            let name = (file.path as NSString).lastPathComponent
            let original = name.range(of: "___").map { String(name[$0.upperBound...]) } ?? name
            return Attachment(itemID: unlinkedItemID, fieldID: stableID(unlinkedItemID, file.path), fileName: original, entry: file)
        }
    }

    // MARK: - Helpers

    static func text(_ value: Any?) -> String {
        switch value {
        case let string as String: return string
        case let number as NSNumber: return number.stringValue
        default: return ""
        }
    }

    /// 元の場所から決まる ID。同じファイルをもう一度取り込んだときに、同じアイテムだと分かるようにする
    static func stableID(_ parts: String...) -> String {
        // 区切りに使えない文字を長さで補い、別の組み合わせが同じ並びにならないようにする
        let seed = parts.map { "\($0.utf8.count):\($0)" }.joined(separator: "|")
        let digest = Array(SHA256.hash(data: Data("thoth.1password|\(seed)".utf8)))
        return digest.withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)).uuidString }
    }

    // MARK: - Merge

    /// 以前に取り込んだアイテムを、新しい内容で更新する（純粋関数）。
    ///
    /// Thoth で足したフィールドは末尾に残す。選択パネルに出すかどうかも、Thoth での設定を優先する
    static func merged(_ item: SecureMenuItem, into existing: SecureMenuItem) -> SecureMenuItem {
        var merged = item
        merged.fields = item.fields.map { field in
            guard let current = existing.fields.first(where: { $0.fieldID == field.fieldID }) else { return field }
            // 1Password の履歴に無い、Thoth で変えたときの旧値も残す
            let known = Set(field.history.map(\.value))
            let history = (field.history + current.history.filter { !known.contains($0.value) })
                .sorted { $0.replacedAt < $1.replacedAt }
            return field.updating(isHiddenInPicker: current.isHiddenInPicker, history: history)
        }
        let importedIDs = Set(item.fields.map(\.fieldID))
        merged.fields += existing.fields.filter { !importedIDs.contains($0.fieldID) }
        return merged
    }

    /// 保存した添付ファイルを、アイテムの添付欄に入れる（純粋関数）。同じものが既にあれば置き換え、メモは残す
    static func attaching(_ saved: [(source: Attachment, file: SecureAttachment)], to items: [SecureMenuItem]) -> [SecureMenuItem] {
        let byItem = Dictionary(grouping: saved, by: \.source.itemID)
        return items.map { item in
            guard let files = byItem[item.itemID] else { return item }
            var item = item
            for (source, file) in files {
                var file = file
                let index = item.fields.firstIndex { $0.fieldID == source.fieldID }
                if let index = index, let note = item.fields[index].attachment?.note { file.note = note }
                let field = SecureMenuItem.Field(fieldID: source.fieldID, fileName: source.fileName, attachment: file)
                if let index = index { item.fields[index] = field } else { item.fields.append(field) }
            }
            return item.withAttachmentsLast
        }
    }
}
