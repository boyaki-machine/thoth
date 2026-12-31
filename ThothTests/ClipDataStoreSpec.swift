import AppKit
import Quick
import Nimble
@testable import Thoth

/// クリップ .data ファイルの暗号化ストアのスペック。
/// 鍵はテスト専用のものを注入する（Keychain には触れない）。
class ClipDataStoreSpec: QuickSpec {
    override class func spec() {
        var workDirectory: URL!
        let testKey = Data((0..<32).map { UInt8($0 &+ 7) })

        beforeEach {
            workDirectory = FileManager.default.temporaryDirectory
                .appendingPathComponent("clipy-clipdata-test-\(UUID().uuidString)", isDirectory: true)
            try? FileManager.default.createDirectory(at: workDirectory, withIntermediateDirectories: true)
        }
        afterEach {
            try? FileManager.default.removeItem(at: workDirectory)
        }

        func path(_ name: String) -> String {
            return workDirectory.appendingPathComponent(name).path
        }

        describe("Encrypted read/write") {

            it("Round-trips data through encryption") {
                let store = ClipDataStore(key: testKey)
                let original = Data("clip content 日本語".utf8)

                expect(store.write(original, toPath: path("clip.data"))) == true
                expect(store.read(fromPath: path("clip.data"))) == original
            }

            it("Writes the CLPYDAT magic and does not store plaintext") {
                let store = ClipDataStore(key: testKey)
                let original = Data("visible secret text".utf8)
                _ = store.write(original, toPath: path("clip.data"))

                let raw = try! Data(contentsOf: URL(fileURLWithPath: path("clip.data")))
                expect(raw.prefix(7)) == Data("CLPYDAT".utf8)
                expect(raw.range(of: original)) == nil
            }

            it("Fails to read with a different key (GCM tag mismatch)") {
                let store = ClipDataStore(key: testKey)
                _ = store.write(Data("secret".utf8), toPath: path("clip.data"))

                let otherStore = ClipDataStore(key: Data((0..<32).map { UInt8($0 &+ 99) }))
                expect(otherStore.read(fromPath: path("clip.data"))) == nil
            }

            it("Fails to read tampered ciphertext") {
                let store = ClipDataStore(key: testKey)
                _ = store.write(Data("secret".utf8), toPath: path("clip.data"))

                var raw = try! Data(contentsOf: URL(fileURLWithPath: path("clip.data")))
                raw[raw.count - 1] ^= 0x01
                try! raw.write(to: URL(fileURLWithPath: path("clip.data")))
                expect(store.read(fromPath: path("clip.data"))) == nil
            }
        }

        describe("Legacy plaintext compatibility") {

            it("Reads a legacy plaintext file as-is") {
                let legacy = Data("legacy plaintext archive".utf8)
                try! legacy.write(to: URL(fileURLWithPath: path("legacy.data")))

                let store = ClipDataStore(key: testKey)
                expect(store.read(fromPath: path("legacy.data"))) == legacy
            }

            it("Does not write anything when no key is available (never leaves plaintext)") {
                let store = ClipDataStore(key: nil)
                expect(store.write(Data("no key data".utf8), toPath: path("plain.data"))) == false
                expect(FileManager.default.fileExists(atPath: path("plain.data"))) == false
            }

            it("Still reads legacy plaintext when no key is available") {
                let legacy = Data("legacy plaintext archive".utf8)
                try! legacy.write(to: URL(fileURLWithPath: path("legacy.data")))
                expect(ClipDataStore(key: nil).read(fromPath: path("legacy.data"))) == legacy
            }
        }

        describe("Plaintext sweep") {

            it("Tells encrypted files apart by the first bytes only") {
                let store = ClipDataStore(key: testKey)
                _ = store.write(Data("x".utf8), toPath: path("sealed.data"))
                try! Data("bplist00".utf8).write(to: URL(fileURLWithPath: path("plain.data")))
                try! Data().write(to: URL(fileURLWithPath: path("empty.data")))
                expect(ClipDataStore.isEncrypted(atPath: path("sealed.data"))) == true
                expect(ClipDataStore.isEncrypted(atPath: path("plain.data"))) == false
                expect(ClipDataStore.isEncrypted(atPath: path("empty.data"))) == false
                expect(ClipDataStore.isEncrypted(atPath: path("missing.data"))) == false
            }

            it("Encrypts existing plaintext .data files and skips encrypted ones") {
                let store = ClipDataStore(key: testKey)
                // 平文2つ + 暗号化済み1つ + 対象外拡張子1つ。
                // 平文は実際のクリップのアーカイブにする（クリップとして読めないものは暗号化しない）
                func plainClip(_ text: String) -> Data {
                    let clip = CPYClipData(image: NSImage(size: NSSize(width: 1, height: 1)))
                    clip.image = nil
                    clip.types = [.deprecatedString]
                    clip.stringValue = text
                    return try! NSKeyedArchiver.archivedData(withRootObject: clip, requiringSecureCoding: false)
                }
                let plain1 = plainClip("plain-1")
                let plain2 = plainClip("plain-2")
                let already = Data("already".utf8)
                try! plain1.write(to: URL(fileURLWithPath: path("a.data")))
                try! plain2.write(to: URL(fileURLWithPath: path("b.data")))
                _ = store.write(already, toPath: path("c.data"))
                try! Data("not-a-clip".utf8).write(to: URL(fileURLWithPath: path("d.txt")))

                store.encryptPlaintextFiles(inDirectory: workDirectory.path)

                // すべての .data が暗号化形式になり、内容は保持される
                for (file, content) in [("a.data", plain1), ("b.data", plain2), ("c.data", already)] {
                    let raw = try! Data(contentsOf: URL(fileURLWithPath: path(file)))
                    expect(raw.prefix(7)) == Data("CLPYDAT".utf8)
                    expect(store.read(fromPath: path(file))) == content
                }
                // .data 以外は触らない
                let untouched = try! Data(contentsOf: URL(fileURLWithPath: path("d.txt")))
                expect(untouched) == Data("not-a-clip".utf8)
            }
        }
    }
}
