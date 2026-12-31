//
//  SecureAttachmentStore.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Foundation

/// 添付ファイルの本体の置き場所。「ファイルの暗号化」と同じ形式で暗号化し、中身を推測できない名前で置く。
///
/// 一度書いたファイルは書き換えない。差し替えやパスワードの変更では新しいファイルを作るので、
/// 途中で止まっても前のファイルが残り、取り消し（⌘Z）でも元に戻せる。
/// 読み書きには時間がかかるので、メインスレッドから直接呼ばないこと
struct SecureAttachmentStore {

    enum StoreError: LocalizedError, Equatable {
        case folderNotFound
        case fileNotFound
        case notRegularFile
        case tooLarge

        var errorDescription: String? {
            switch self {
            case .folderNotFound: return L10n.secureAttachmentFolderNotFound
            case .fileNotFound:   return L10n.secureAttachmentFileNotFound
            case .notRegularFile: return L10n.secureAttachmentNotRegularFile
            case .tooLarge:       return L10n.secureAttachmentTooLargeFormat(maximumFileSize / 1_000_000)
            }
        }
    }

    /// 1 ファイルの大きさの上限。全体をメモリに読んで暗号化するため
    static let maximumFileSize = 200_000_000
    /// 選んだ場所の中に作るフォルダの名前。言語を切り替えても変わらないように、訳さない
    static let folderName = "Thoth Attachments"
    /// どのファイルが何かを書いた一覧（暗号化する）。Thoth が無くても、パスワードがあれば対応が分かる
    static let indexFileName = "index.json.\(CryptoService.encryptedExtension)"

    let folder: URL

    /// ゴミ箱へ移す処理。テストで利用者のゴミ箱を使わないように差し替える
    static var trash: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }

    // MARK: - Folder

    static var defaultFolder: URL {
        return URL(fileURLWithPath: CPYUtilities.applicationSupportFolder(), isDirectory: true)
            .appendingPathComponent("Attachments", isDirectory: true)
    }

    /// 設定されている保存先
    static var current: SecureAttachmentStore {
        let path = AppEnvironment.current.defaults.string(forKey: Constants.UserDefaults.secureAttachmentFolder) ?? ""
        return SecureAttachmentStore(folder: path.isEmpty ? defaultFolder : URL(fileURLWithPath: path, isDirectory: true))
    }

    /// 保存先を切り替える。ファイルは動かさない
    static func setCurrent(_ store: SecureAttachmentStore) {
        let defaults = AppEnvironment.current.defaults
        if store.isDefault {
            defaults.removeObject(forKey: Constants.UserDefaults.secureAttachmentFolder)
        } else {
            defaults.set(store.folder.path, forKey: Constants.UserDefaults.secureAttachmentFolder)
        }
    }

    /// 利用者が選んだ場所から保存先を決める（純粋関数）。ほかのファイルと混ざらないように、専用のフォルダを作る
    static func folder(inChosen chosen: URL) -> URL {
        return chosen.lastPathComponent == folderName ? chosen : chosen.appendingPathComponent(folderName, isDirectory: true)
    }

    /// iCloud Drive などに同期される場所か
    static func isSynced(_ folder: URL) -> Bool {
        let path = folder.standardizedFileURL.path
        if ["/Library/Mobile Documents/", "/Library/CloudStorage/"].contains(where: path.contains) { return true }
        // まだ無いフォルダは、置き場所のほうで見る
        return [folder, folder.deletingLastPathComponent()].contains { FileManager.default.isUbiquitousItem(at: $0) }
    }

    var isDefault: Bool { folder.standardizedFileURL.path == Self.defaultFolder.standardizedFileURL.path }

    /// 別の名前（シンボリックリンク、大文字と小文字の違いなど）で同じフォルダを指しているか
    func isSameLocation(as other: SecureAttachmentStore) -> Bool {
        let folders = [folder, other.folder].map { $0.resolvingSymlinksInPath().standardizedFileURL }
        if folders[0].path == folders[1].path { return true }
        let identifiers = folders.map { try? $0.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier }
        guard let own = identifiers[0], let others = identifiers[1] else { return false }
        return own.isEqual(others)
    }

    var folderExists: Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    /// 保存先を使える状態にする。選んだフォルダが見つからないときは、作り直さずに失敗させる
    /// （外したディスクの場所に空のフォルダを作ると、つなぎ直したときに食い違うため）
    func prepare(createsFolder: Bool = false) throws {
        guard !folderExists else { return }
        guard isDefault || createsFolder else { throw StoreError.folderNotFound }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
    }

    // MARK: - Files

    func url(for fileID: String) -> URL {
        return folder.appendingPathComponent("\(fileID).\(CryptoService.encryptedExtension)")
    }

    func contains(_ fileID: String) -> Bool {
        return FileManager.default.fileExists(atPath: url(for: fileID).path)
    }

    /// 添付する元のファイルを読む
    static func readOriginal(_ url: URL) throws -> Data {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true else { throw StoreError.notRegularFile }
        guard values.fileSize ?? 0 <= maximumFileSize else { throw StoreError.tooLarge }
        return try Data(contentsOf: url)
    }

    /// 暗号化して新しいファイルに保存する。同じパスワードで開けることと、書いた内容が同じことを確かめてから返す
    func save(_ data: Data, password: String, note: String = "", updatedAt: Date = Date()) throws -> SecureAttachment {
        try prepare()
        let sealed = try SecureItemsTransfer.seal(data, password: password)
        let fileID = UUID().uuidString
        try SecureItemsTransfer.writeOwnerOnly(sealed, to: url(for: fileID))
        guard try Data(contentsOf: url(for: fileID)) == sealed else {
            delete([fileID])
            throw CryptoService.CryptoError.encryptFailed
        }
        return SecureAttachment(fileID: fileID, size: data.count, updatedAt: updatedAt, note: note, password: password)
    }

    func open(_ attachment: SecureAttachment) throws -> Data {
        guard contains(attachment.fileID) else { throw folderExists ? StoreError.fileNotFound : StoreError.folderNotFound }
        return try SecureItemsTransfer.open(Data(contentsOf: url(for: attachment.fileID)), password: attachment.password)
    }

    /// 要らなくなったファイルを macOS のゴミ箱へ移す（暗号化されたまま）。移せなければ、その場に残す
    func moveToTrash(_ fileIDs: Set<String>) {
        for fileID in fileIDs where contains(fileID) {
            do {
                try Self.trash(url(for: fileID))
            } catch {
                NSLog("[SecureAttachmentStore] moveToTrash: failed (code \((error as NSError).code)), the file is kept")
            }
        }
    }

    /// 完全に消す。どこからも使われていないと分かっているものだけに使うこと
    func delete(_ fileIDs: Set<String>) {
        fileIDs.forEach { try? FileManager.default.removeItem(at: url(for: $0)) }
    }

    // MARK: - Index

    private struct IndexEntry: Encodable {
        let file: String
        let name: String
        let item: String
        let note: String
        let updatedAt: Date
    }

    /// 一覧の中身を作る（純粋関数）
    static func indexData(of items: [SecureMenuItem]) throws -> Data {
        let entries = items.flatMap { item in
            item.attachmentFields.compactMap { field in
                field.attachment.map {
                    IndexEntry(file: "\($0.fileID).\(CryptoService.encryptedExtension)", name: field.label,
                               item: item.title, note: $0.note, updatedAt: $0.updatedAt)
                }
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(entries)
    }

    func writeIndex(of items: [SecureMenuItem], password: String) throws {
        guard folderExists else { return }
        try SecureItemsTransfer.writeOwnerOnly(SecureItemsTransfer.seal(Self.indexData(of: items), password: password),
                                               to: folder.appendingPathComponent(Self.indexFileName))
    }

    // MARK: - Move

    /// 使っているファイルを別の保存先へ写し、内容が同じことを確かめる。**元のファイルは消さない**
    ///
    /// - Returns: 元の場所に無く、写せなかったファイルの数
    func copyFiles(_ fileIDs: Set<String>, to destination: SecureAttachmentStore) throws -> Int {
        try destination.prepare(createsFolder: true)
        // 同じ場所へ「移す」と、元の片付けで本体そのものを消してしまう
        guard !isSameLocation(as: destination) else { throw CocoaError(.fileWriteFileExists) }
        var missing = 0
        var copied = Set<String>()
        do {
            for fileID in fileIDs.sorted() {
                guard contains(fileID) else {
                    if !destination.contains(fileID) { missing += 1 }
                    continue
                }
                try autoreleasepool {
                    let data = try Data(contentsOf: url(for: fileID))
                    if destination.contains(fileID), try Data(contentsOf: destination.url(for: fileID)) == data { return }
                    try SecureItemsTransfer.writeOwnerOnly(data, to: destination.url(for: fileID))
                    copied.insert(fileID)
                    guard try Data(contentsOf: destination.url(for: fileID)) == data else { throw CocoaError(.fileWriteUnknown) }
                }
            }
        } catch {
            destination.delete(copied)
            throw error
        }
        return missing
    }

    /// 移し終えた後に、一覧だけが残ったフォルダを消す。ほかのファイルが 1 つでもあれば何もしない
    func removeFolderIfUnused() {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path),
              Set(names).isSubset(of: [Self.indexFileName, ".DS_Store"]) else { return }
        try? FileManager.default.removeItem(at: folder)
    }

    // MARK: - Password

    struct Reencryption {
        var items: [SecureMenuItem]
        /// 新しく作ったファイル
        var created = Set<String>()
        /// 作り直したので要らなくなったファイル
        var replaced = Set<String>()
        /// 見つからない、または開けないために、前のままにしたファイルの数
        var skipped = 0
    }

    /// すべての添付ファイルを新しいパスワードで暗号化し直す。**前のファイルは消さない**
    ///
    /// - Parameter progress: 1 つ終わるたびに、済んだ数を渡す
    func reencrypt(_ items: [SecureMenuItem], password: String, progress: (Int) -> Void = { _ in }) throws -> Reencryption {
        var result = Reencryption(items: items)
        // 同じファイルを複数のアイテムが指していても、作り直すのは 1 回にする
        var renewed: [String: SecureAttachment] = [:]
        var done = 0
        do {
            for itemIndex in items.indices {
                for (fieldIndex, field) in items[itemIndex].fields.enumerated() {
                    guard let attachment = field.attachment else { continue }
                    var updated = renewed[attachment.fileID]
                    if updated == nil {
                        updated = try autoreleasepool {
                            guard let data = try? open(attachment) else { return nil }
                            return try save(data, password: password)
                        }
                    }
                    done += 1
                    progress(done)
                    guard let file = updated else { result.skipped += 1; continue }
                    renewed[attachment.fileID] = file
                    result.created.insert(file.fileID)
                    result.replaced.insert(attachment.fileID)
                    let value = SecureAttachment(fileID: file.fileID, size: file.size, updatedAt: attachment.updatedAt,
                                                 note: attachment.note, password: password).value
                    result.items[itemIndex].fields[fieldIndex] = field.updating(value: value)
                }
            }
        } catch {
            delete(result.created)
            throw error
        }
        return result
    }

    // MARK: - Names

    /// 取り出すときの名前を決める（純粋関数）。使えない文字を無くし、同じ名前には番号を付ける
    static func uniqueName(for original: String, used: inout Set<String>) -> String {
        let safe = safeName(original) as NSString
        let pathExtension = safe.pathExtension.utf8.count <= 20 ? safe.pathExtension : ""
        let stem = pathExtension.isEmpty ? safe as String : safe.deletingPathExtension
        var number = 1
        while true {
            let suffix = (number == 1 ? "" : " \(number)") + (pathExtension.isEmpty ? "" : ".\(pathExtension)")
            let name = truncated(stem, toBytes: maximumNameLength - suffix.utf8.count) + suffix
            // 大文字と小文字だけが違う名前も、同じファイルになるので分ける
            if used.insert(name.precomposedStringWithCanonicalMapping.lowercased()).inserted { return name }
            number += 1
        }
    }

    /// ファイル名の長さの上限（バイト）。APFS の上限 255 から、書き込み中の一時的な名前の分を引いた余裕を持たせる
    private static let maximumNameLength = 180

    /// ファイル名に使えない文字と、別の場所を指しうる名前を無くす
    static func safeName(_ name: String) -> String {
        let forbidden = CharacterSet(charactersIn: "/:\\").union(.controlCharacters).union(.newlines)
        let replaced = name.components(separatedBy: forbidden).joined(separator: "_")
        let trimmed = String(replaced.drop { $0 == "." || $0 == " " })
        return trimmed.isEmpty ? "attachment" : trimmed
    }

    private static func truncated(_ text: String, toBytes limit: Int) -> String {
        var result = text
        while result.utf8.count > limit { result.removeLast() }
        return result
    }
}
