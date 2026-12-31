import Foundation
import Nimble
import Quick
@testable import Thoth

// 1Password の書き出しファイルを開く、ZIP の読み取りのテスト。
// 見本は macOS の zip コマンドで作る（読み取りの実装と同じ勘違いをしないように、別の実装で確かめる）

/// 見本の ZIP を作る。渡したファイルをフォルダごとまとめる
func makeZip(_ files: [String: Data], options: [String] = []) -> Data? {
    let manager = FileManager.default
    let directory = manager.temporaryDirectory.appendingPathComponent("thoth-zip-\(UUID().uuidString)", isDirectory: true)
    let content = directory.appendingPathComponent("content", isDirectory: true)
    defer { try? manager.removeItem(at: directory) }
    do {
        try manager.createDirectory(at: content, withIntermediateDirectories: true)
        for (path, data) in files {
            let url = content.appendingPathComponent(path)
            try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url)
        }
    } catch {
        return nil
    }
    let output = directory.appendingPathComponent("archive.zip")
    let command = "cd \(CryptoService.shellQuoted(content.path)) && /usr/bin/zip -q -r "
        + (options + [CryptoService.shellQuoted(output.path), "."]).joined(separator: " ")
    guard CPYUtilities.runCommand("/bin/sh", ["-c", command]).status == 0 else { return nil }
    return try? Data(contentsOf: output)
}

class ZipArchiveReaderSpec: QuickSpec {

    private static let text = Data(String(repeating: "Sample ダミー 🔑\n", count: 500).utf8)
    private static let files = ["export.data": text, "files/abc___写真.png": Data([0, 1, 2, 255]), "empty": Data()]

    private static func read(_ path: String, in zip: Data?) throws -> Data? {
        guard let zip = zip else { return nil }
        let archive = try ZipArchiveReader(data: zip)
        return try archive.entries.first { $0.path == path }.map { try archive.read($0) }
    }

    override class func spec() {
        describe("ZIP の読み取り") {

            it("圧縮された項目・されていない項目・空の項目を、元どおりに取り出す") {
                for options in [[], ["-0"]] {
                    let zip = makeZip(files, options: options)
                    expect(try read("export.data", in: zip)) == text
                    expect(try read("empty", in: zip)) == Data()
                    let archive = try? zip.map { try ZipArchiveReader(data: $0) }
                    let photo = archive?.entries.first { $0.path.hasPrefix("files/abc") }
                    expect(photo.flatMap { try? archive?.read($0) }) == Data([0, 1, 2, 255])
                }
            }

            it("上限を超える大きさの項目は、展開せずに断る") {
                guard let archive = try? makeZip(files).map({ try ZipArchiveReader(data: $0) }),
                      let entry = archive.entries.first(where: { $0.path == "export.data" }) else { return fail("zip failed") }
                expect(try archive.read(entry, maximumSize: text.count)) == text
                expect { try archive.read(entry, maximumSize: text.count - 1) }.to(throwError(ZipArchiveReader.ZipError.malformed))
            }

            it("ZIP64 の形式でも読める") {
                expect(try read("export.data", in: makeZip(files, options: ["-fz"]))) == text
            }

            it("末尾にコメントが付いていても読める") {
                guard var zip = makeZip(files) else { return fail("zip failed") }
                let comment = Data("comment".utf8)
                zip[zip.count - 2] = UInt8(comment.count)
                expect(try read("export.data", in: zip + comment)) == text
            }

            it("途中で切れたファイルは、落ちずにエラーにする") {
                guard let zip = makeZip(["export.data": Data("hello".utf8)]) else { return fail("zip failed") }
                for length in 0..<zip.count {
                    expect { try ZipArchiveReader(data: zip.prefix(length)) }.to(throwError())
                }
            }

            it("どのバイトが壊れていても、落ちたり違う中身を返したりしない") {
                let original = Data("hello hello hello hello".utf8)
                guard let zip = makeZip(["export.data": original]) else { return fail("zip failed") }
                for position in 0..<zip.count {
                    var broken = zip
                    broken[position] ^= 0xff
                    let content = try? read("export.data", in: broken)
                    expect(content == nil || content == original).to(beTrue(), description: "position \(position)")
                }
            }

            it("暗号化された ZIP は受け付けない") {
                let zip = makeZip(["export.data": Data("secret".utf8)], options: ["-P", "dummy"])
                expect { try read("export.data", in: zip) }.to(throwError(ZipArchiveReader.ZipError.unsupported))
            }
        }
    }
}
