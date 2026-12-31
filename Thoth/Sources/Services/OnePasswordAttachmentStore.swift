//
//  OnePasswordAttachmentStore.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Foundation

/// 1Password の添付ファイルを、「ファイルの暗号化」と同じ形式で暗号化してフォルダに保存する。
/// 平文は一度もディスクに書かない
enum OnePasswordAttachmentStore {

    /// 拡張子を含むファイル名の長さの上限（バイト）。APFS の上限 255 から、書き込み中の一時的な名前の分を引いた余裕を持たせる
    private static let maximumNameLength = 180

    /// 選んだ場所の中に新しいフォルダを作り、すべての添付ファイルを保存する。
    /// 1 つでも失敗したら、作ったフォルダごと消して失敗を返す。時間がかかるので、メインスレッドから直接呼ばないこと
    ///
    /// - Returns: 作ったフォルダ
    static func save(_ attachments: [OnePasswordImporter.Attachment], from archive: ZipArchiveReader,
                     into parent: URL, folderName: String, password: String) throws -> URL {
        let folder = try makeFolder(in: parent, name: folderName)
        do {
            var usedNames = Set<String>()
            for attachment in attachments {
                try autoreleasepool {
                    let name = uniqueName(for: attachment.outputName, used: &usedNames)
                    let sealed = try SecureItemsTransfer.seal(archive.read(attachment.entry), password: password)
                    try SecureItemsTransfer.writeOwnerOnly(sealed, to: folder.appendingPathComponent(name))
                }
            }
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
        return folder
    }

    /// 既にある名前なら番号を付ける。既存のフォルダに混ぜないので、失敗したときに安心して消せる
    private static func makeFolder(in parent: URL, name: String) throws -> URL {
        var folder = parent.appendingPathComponent(name, isDirectory: true)
        var number = 2
        while FileManager.default.fileExists(atPath: folder.path) {
            folder = parent.appendingPathComponent("\(name) \(number)", isDirectory: true)
            number += 1
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        return folder
    }

    /// 重ならない保存名を決める（純粋関数）。大文字と小文字だけが違う名前も、同じファイルになるので分ける
    static func uniqueName(for original: String, used: inout Set<String>) -> String {
        let safe = safeName(original) as NSString
        let pathExtension = safe.pathExtension.utf8.count <= 20 ? safe.pathExtension : ""
        let stem = pathExtension.isEmpty ? safe as String : safe.deletingPathExtension
        var number = 1
        while true {
            let suffix = (number == 1 ? "" : " \(number)") + (pathExtension.isEmpty ? "" : ".\(pathExtension)")
                + ".\(CryptoService.encryptedExtension)"
            let name = truncated(stem, toBytes: maximumNameLength - suffix.utf8.count) + suffix
            if used.insert(name.precomposedStringWithCanonicalMapping.lowercased()).inserted { return name }
            number += 1
        }
    }

    /// ファイル名に使えない文字と、別の場所を指しうる名前を無くす
    private static func safeName(_ name: String) -> String {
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
