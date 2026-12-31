import Foundation
import Quick
import Nimble
@testable import Thoth

// MARK: - In-Memory Data & Iteration Count

/// ファイルを介さない暗号化（セキュア情報の Export / Import が使う）と、反復回数の互換
class CryptoServiceDataSpec: QuickSpec {
    override class func spec() {

        describe("V2 iteration count") {

            // 反復回数を 20 万回にしていた v1.6.6 以前のファイル。Swift の実装とは独立に、
            // Python の hashlib / hmac と openssl で作った固定値。
            // パスワード "v2-pass"、平文 "v2 cbc secret 日本語"
            let v2Fixture = "Q0xQWUVOQwIAAAMNQAZ26IC/4hOmmPzBbV7k0GDaH1ZSj82GTGimMI4q3qvfU2FsdGVkX18BAgMEBQYHCFsarE1GIrKaAivuWmTTHB5esy7r9Lsvbr4+eQmTTN8D"

            it("Decrypts a fixed v2 fixture written with 200,000 iterations") {
                guard let container = Data(base64Encoded: v2Fixture) else { return fail("broken fixture") }
                let plain = try? CryptoService().openData(container, password: "v2-pass")
                expect(plain) == Data("v2 cbc secret 日本語".utf8)
            }

            // 回数はヘッダーから読まれる。書く値と使う値がずれると、openssl の手順でも開けなくなる
            it("Writes 600,000 iterations into the header") {
                let container = try? CryptoService().sealData(Data("x".utf8), password: "pw")
                expect(container?.subdata(in: 9..<13)) == Data([0x00, 0x09, 0x27, 0xC0])
            }
        }

        describe("In-memory data") {

            var service: CryptoService!

            beforeEach { service = CryptoService() }

            it("Round-trips data, including empty data") {
                for plain in [Data(), Data("a\r\n日本語👨‍👩‍👧‍👦".utf8), Data(repeating: 0xFF, count: 4096)] {
                    let container = try? service.sealData(plain, password: "pw")
                    expect(container.flatMap { try? service.openData($0, password: "pw") }) == plain
                }
            }

            it("Rejects a wrong password, tampering and truncation") {
                guard var container = try? service.sealData(Data("secret".utf8), password: "pw") else {
                    return fail("seal failed")
                }
                expect { try service.openData(container, password: "wrong") }.to(throwError())
                expect { try service.openData(container, password: "") }.to(throwError())
                expect { try service.openData(container.prefix(10), password: "pw") }.to(throwError())
                container[container.count - 1] ^= 1
                expect { try service.openData(container, password: "pw") }.to(throwError())
            }

            it("Rejects data that is not a container") {
                expect { try service.openData(Data("{}".utf8), password: "pw") }.to(throwError())
                expect { try service.openData(Data(), password: "pw") }.to(throwError())
            }

            // フォルダ由来の中身は tar なので、データとして返すと取り込み側が誤って解釈する
            it("Rejects a container made from a folder") {
                let directory = FileManager.default.temporaryDirectory
                    .appendingPathComponent("thoth-crypto-data-\(UUID().uuidString)", isDirectory: true)
                defer { try? FileManager.default.removeItem(at: directory) }
                let folder = directory.appendingPathComponent("folder", isDirectory: true)
                let encrypted = directory.appendingPathComponent("folder.enc")
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                waitUntil(timeout: .seconds(10)) { done in
                    service.encrypt(inputURL: folder, outputURL: encrypted, password: "pw") { _ in done() }
                }
                guard let container = try? Data(contentsOf: encrypted) else { return fail("encryption failed") }
                expect { try service.openData(container, password: "pw") }.to(throwError())
            }
        }
    }
}
