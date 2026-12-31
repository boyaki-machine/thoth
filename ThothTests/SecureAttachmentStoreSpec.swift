import Foundation
import Nimble
import Quick
@testable import Thoth

/// 添付ファイルのテスト用の置き場所。利用者の保存先・設定・ゴミ箱に触れないように差し替える
final class AttachmentHarness {

    private static let suiteName = "SecureAttachmentTests"
    private let originalTrash = SecureAttachmentStore.trash
    private(set) var root = URL(fileURLWithPath: "/")
    private(set) var trashed: [String] = []
    let service = SecureMenuService(keychainService: "io.github.boyaki-machine.ThothTests.Attachment")

    var store: SecureAttachmentStore { SecureAttachmentStore(folder: root.appendingPathComponent("store", isDirectory: true)) }
    var fileNames: [String] { names(in: store) }

    func names(in store: SecureAttachmentStore) -> [String] {
        return ((try? FileManager.default.contentsOfDirectory(atPath: store.folder.path)) ?? []).sorted()
    }

    func setUp() {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("thoth-attach-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: store.folder, withIntermediateDirectories: true)
        trashed = []
        SecureAttachmentStore.trash = { [weak self] url in
            self?.trashed.append(url.deletingPathExtension().lastPathComponent)
            try FileManager.default.removeItem(at: url)
        }
        service.deleteAllItems()
        let defaults = UserDefaults(suiteName: Self.suiteName) ?? .standard
        AppEnvironment.push(environment: Environment(secureMenuService: service, defaults: defaults))
        SecureAttachmentStore.setCurrent(store)
    }

    func tearDown() {
        AppEnvironment.current.defaults.removePersistentDomain(forName: Self.suiteName)
        AppEnvironment.popLast()
        service.deleteAllItems()
        SecureAttachmentStore.trash = originalTrash
        try? FileManager.default.removeItem(at: root)
    }

    /// 添付する元のファイルを作る
    func original(_ name: String, _ content: String = "plain content") -> URL {
        let url = root.appendingPathComponent(name)
        try? Data(content.utf8).write(to: url)
        return url
    }
}

// 添付ファイルの本体の置き場所のテスト

class SecureAttachmentStoreSpec: QuickSpec {

    private typealias Store = SecureAttachmentStore

    override class func spec() {
        let harness = AttachmentHarness()
        beforeEach { harness.setUp() }
        afterEach { harness.tearDown() }

        fileSpecs(harness)
        folderSpecs(harness)
        moveSpecs(harness)
        passwordSpecs(harness)
        nameSpecs()
    }

    // MARK: - Files

    private static func fileSpecs(_ harness: AttachmentHarness) {
        describe("本体の保存") {

            it("名前も中身も分からない形で、本人だけが読める権限で置き、元に戻せる") {
                let plain = Data("plain attachment content".utf8)
                guard let file = try? harness.store.save(plain, password: "dummy-password") else { return fail("save failed") }
                let url = harness.store.url(for: file.fileID)
                expect(harness.fileNames) == [url.lastPathComponent]
                expect((try? Data(contentsOf: url))?.range(of: plain)) == nil
                expect((try? FileManager.default.attributesOfItem(atPath: url.path))?[.posixPermissions] as? Int) == 0o600
                expect(try harness.store.open(file)) == plain
                expect(file.size) == plain.count
            }

            it("フォルダと大きすぎるファイルは、読まずに断る") {
                expect { try Store.readOriginal(harness.root) }.to(throwError(Store.StoreError.notRegularFile))
                let url = harness.original("big")
                let handle = try? FileHandle(forWritingTo: url)
                try? handle?.truncate(atOffset: UInt64(Store.maximumFileSize) + 1)
                try? handle?.close()
                expect { try Store.readOriginal(url) }.to(throwError(Store.StoreError.tooLarge))
            }

            it("一覧は暗号化して置き、パスワードがあれば対応が分かる") {
                guard let file = try? harness.store.save(Data([1]), password: "dummy-password") else { return fail("save failed") }
                let item = SecureMenuItem(title: "Bank", fields: [SecureMenuItem.Field(fileName: "a.pdf", attachment: file)])
                try? harness.store.writeIndex(of: [item], password: "dummy-password")
                let sealed = (try? Data(contentsOf: harness.store.folder.appendingPathComponent(Store.indexFileName))) ?? Data()
                let index = (try? SecureItemsTransfer.open(sealed, password: "dummy-password")).map { String(bytes: $0, encoding: .utf8) ?? "" }
                expect(index).to(contain("a.pdf"))
                expect(index).to(contain(file.fileID))
                expect(index).toNot(contain("dummy-password"))
            }
        }
    }

    // MARK: - Folder

    private static func folderSpecs(_ harness: AttachmentHarness) {
        describe("保存先") {

            it("選んだ場所に専用のフォルダを使い、専用のフォルダを選んだら重ねない") {
                let chosen = URL(fileURLWithPath: "/dummy/Files", isDirectory: true)
                expect(Store.folder(inChosen: chosen).path) == "/dummy/Files/Thoth Attachments"
                expect(Store.folder(inChosen: Store.folder(inChosen: chosen)).path) == "/dummy/Files/Thoth Attachments"
            }

            it("標準に戻すと設定を残さない") {
                expect(Store.current.folder.path) == harness.store.folder.path
                Store.setCurrent(Store(folder: Store.defaultFolder))
                expect(AppEnvironment.current.defaults.string(forKey: Constants.UserDefaults.secureAttachmentFolder)) == nil
                expect(Store.current.isDefault) == true
            }

            it("選んだフォルダが見つからないときは、作り直さずに失敗する") {
                let lost = Store(folder: harness.root.appendingPathComponent("lost"))
                expect { try lost.save(Data([1]), password: "dummy-password") }.to(throwError(Store.StoreError.folderNotFound))
                expect(lost.folderExists) == false
            }

            it("同期されるフォルダを見分ける") {
                expect(Store.isSynced(URL(fileURLWithPath: "/dummy/Library/Mobile Documents/x"))) == true
                expect(Store.isSynced(URL(fileURLWithPath: "/dummy/Library/CloudStorage/x/y"))) == true
                expect(Store.isSynced(harness.root)) == false
            }
        }
    }

    // MARK: - Move

    private static func moveSpecs(_ harness: AttachmentHarness) {
        describe("保存先の変更") {

            it("元を残して写し、見つからなかった数を返す") {
                guard let file = try? harness.store.save(Data([1]), password: "dummy-password") else { return fail("save failed") }
                let destination = Store(folder: harness.root.appendingPathComponent("new"))
                expect(try harness.store.copyFiles([file.fileID, UUID().uuidString], to: destination)) == 1
                expect(try destination.open(file)) == Data([1])
                expect(harness.store.contains(file.fileID)) == true
            }

            it("別の名前で同じ場所を指しているときは、移さずに失敗し、本体を残す") {
                guard let file = try? harness.store.save(Data([1]), password: "dummy-password") else { return fail("save failed") }
                let link = harness.root.appendingPathComponent("link")
                try? FileManager.default.createSymbolicLink(at: link, withDestinationURL: harness.store.folder)
                let destination = Store(folder: link)
                expect(harness.store.isSameLocation(as: destination)) == true
                expect(harness.store.isSameLocation(as: Store(folder: harness.root.appendingPathComponent("new")))) == false
                expect { try harness.store.copyFiles([file.fileID], to: destination) }.to(throwError())
                expect(harness.store.contains(file.fileID)) == true
            }

            it("途中で失敗したら、写した分を消して元を残す") {
                // 名前の順に写すので、最後の 1 つで失敗させる
                let files = (0..<3).compactMap { _ in try? harness.store.save(Data([1]), password: "dummy-password") }.sorted { $0.fileID < $1.fileID }
                let destination = Store(folder: harness.root.appendingPathComponent("new"))
                try? destination.prepare(createsFolder: true)
                // 写す先に同じ名前のフォルダがあると、書き込めない
                try? FileManager.default.createDirectory(at: destination.url(for: files[2].fileID).appendingPathComponent("x"),
                                                         withIntermediateDirectories: true)
                expect { try harness.store.copyFiles(Set(files.map(\.fileID)), to: destination) }.to(throwError())
                expect(files.dropLast().filter { destination.contains($0.fileID) }).to(beEmpty())
                expect(files.allSatisfy { harness.store.contains($0.fileID) }) == true
            }

            it("ほかのファイルが残っているフォルダは消さない") {
                try? Data([1]).write(to: harness.store.folder.appendingPathComponent(Store.indexFileName))
                try? Data([1]).write(to: harness.store.folder.appendingPathComponent("other"))
                harness.store.removeFolderIfUnused()
                expect(harness.fileNames.count) == 2
                try? FileManager.default.removeItem(at: harness.store.folder.appendingPathComponent("other"))
                harness.store.removeFolderIfUnused()
                expect(harness.store.folderExists) == false
            }
        }
    }

    // MARK: - Password

    private static func passwordSpecs(_ harness: AttachmentHarness) {
        describe("パスワードの変更") {

            it("前のファイルを残して作り直し、開けないものは前のままにする") {
                guard var file = try? harness.store.save(Data("x".utf8), password: "old-password") else { return fail("save failed") }
                file.note = "memo"
                let lost = SecureAttachmentSpec.sample()
                let items = [SecureMenuItem(title: "A", fields: [
                    .init(fieldID: "a", fileName: "a", attachment: file), .init(fieldID: "b", fileName: "b", attachment: lost)
                ])]
                guard let output = try? harness.store.reencrypt(items, password: "new-password") else { return fail("reencrypt failed") }
                let renewed = output.items[0].fields[0].attachment
                expect(renewed?.password) == "new-password"
                expect(renewed?.note) == "memo"
                expect(renewed?.updatedAt) == file.updatedAt
                expect(try renewed.map(harness.store.open)) == Data("x".utf8)
                expect(output.items[0].fields[1].attachment) == lost
                expect(output.skipped) == 1
                expect(output.replaced) == [file.fileID]
                expect(try harness.store.open(file)) == Data("x".utf8)
            }
        }
    }

    // MARK: - Names

    private static func nameSpecs() {
        describe("取り出すときの名前") {

            it("別の場所を指す名前や使えない文字を無くす") {
                var used = Set<String>()
                expect(["../../etc/passwd", ".hidden", "a:b\n.txt", ".."].map { Store.uniqueName(for: $0, used: &used) })
                    == ["_.._etc_passwd", "hidden", "a_b_.txt", "attachment"]
            }

            it("大文字と小文字だけが違う名前にも番号を付ける") {
                var used = Set<String>()
                expect(["a.png", "A.png", "a.png"].map { Store.uniqueName(for: $0, used: &used) }) == ["a.png", "A 2.png", "a 3.png"]
            }

            it("長い名前は、拡張子を残して文字の途中で切らずに縮める") {
                var used = Set<String>()
                let name = Store.uniqueName(for: String(repeating: "あ👨‍👩‍👧", count: 100) + ".png", used: &used)
                expect(name.utf8.count) <= 180
                expect(name).to(endWith(".png"))
                expect(name).toNot(contain("\u{FFFD}"))
            }
        }
    }
}
