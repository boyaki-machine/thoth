//
//  CryptoService+Files.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Foundation

// ファイルとフォルダの暗号化・復号で使う、tar と作業フォルダの扱い。
extension CryptoService {

    // MARK: - Tar

    func runTarCreate(folderURL: URL, tarURL: URL) throws {
        // 親ディレクトリを基準にフォルダ名だけを相対パスで格納する
        let parent = folderURL.deletingLastPathComponent().path
        let name = folderURL.lastPathComponent
        // "--" でオプションの終わりを示す。無いと、"-" で始まるフォルダ名（例: "--use-compress-program=…"）が
        // tar のオプションとして解釈され、失敗したり意図しないコマンドを実行したりする
        let result = CPYUtilities.runCommand("/usr/bin/tar", ["-cf", tarURL.path, "-C", parent, "--", name])
        guard result.status == 0 else { throw CryptoError.tarFailed(result.output) }
    }

    func runTarExtract(tarURL: URL, destinationURL: URL) throws {
        let result = CPYUtilities.runCommand("/usr/bin/tar", ["-xf", tarURL.path, "-C", destinationURL.path])
        guard result.status == 0 else { throw CryptoError.tarFailed(result.output) }
    }

    // MARK: - Work Directory

    private static let workDirectoryPrefix = "clipy-crypto-"

    func makeWorkDirectory() throws -> URL {
        let workDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(Self.workDirectoryPrefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workDirectory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        return workDirectory
    }

    /// 前の起動が途中で落ちて残った作業フォルダを消す。中には平文の tar がありうる。
    /// 起動の後に始まった処理のものは消さない
    static func removeStaleWorkDirectories(in directory: URL = FileManager.default.temporaryDirectory,
                                           createdBefore launchDate: Date) {
        let fileManager = FileManager.default
        guard let contents = try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.creationDateKey]) else { return }
        for url in contents where url.lastPathComponent.hasPrefix(workDirectoryPrefix) {
            // テストの作業フォルダなど、名前の後ろが UUID でないものには触れない
            guard UUID(uuidString: String(url.lastPathComponent.dropFirst(workDirectoryPrefix.count))) != nil,
                  let created = try? url.resourceValues(forKeys: [.creationDateKey]).creationDate, created < launchDate else { continue }
            try? fileManager.removeItem(at: url)
        }
    }

    // MARK: - Quarantine

    private static let quarantineAttribute = "com.apple.quarantine"

    /// ダウンロードした印を、復号した中身に引き継ぐ。
    /// 引き継がないと、暗号化して送られてきたアプリが、開くときの確認（Gatekeeper）を通らずに動く
    static func copyQuarantine(from source: URL, to destination: URL) {
        let length = getxattr(source.path, quarantineAttribute, nil, 0, 0, 0)
        guard length > 0 else { return }
        var value = [UInt8](repeating: 0, count: length)
        guard getxattr(source.path, quarantineAttribute, &value, length, 0, 0) == length else { return }
        let children = FileManager.default.enumerator(at: destination, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
        for url in [destination] + children {
            setxattr(url.path, quarantineAttribute, value, length, 0, XATTR_NOFOLLOW)
        }
    }
}
