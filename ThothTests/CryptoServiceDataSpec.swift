import Foundation
import Quick
import Nimble
@testable import Thoth

// MARK: - In-Memory Data

/// ファイルを介さない暗号化（セキュア情報の Export / Import が使う）
class CryptoServiceDataSpec: QuickSpec {
    override class func spec() {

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
