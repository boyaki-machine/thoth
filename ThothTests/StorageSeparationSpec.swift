import Foundation
import Nimble
import Quick
@testable import Thoth

/// 開発中のビルド（Debug）が、普段使っているリリース版のデータに触れないことのスペック。
/// テスト自体も Debug 版の中で動くので、ここが崩れると、テストを流しただけで
/// 本物のセキュア情報や暗号鍵に触れうる
class StorageSeparationSpec: QuickSpec {
    private static let release = Constants.Storage(isDebugBuild: false)
    private static let debug = Constants.Storage(isDebugBuild: true)

    override class func spec() {
        describe("保存先の名前") {
            func names(_ storage: Constants.Storage) -> [String] {
                return [storage.secureMenuKeychainService, storage.legacySecureMenuKeychainService,
                        storage.databaseKeychainService, storage.legacyDatabaseKeychainService,
                        storage.logFolderName]
            }

            it("リリース版の名前は変わらない（変えると保存済みのデータを読めなくなる）") {
                expect(names(release)) == ["io.github.boyaki-machine.Thoth.SecureMenu", "com.clipy-app.Clipy.SecureMenu",
                                           "io.github.boyaki-machine.Thoth.Database", "com.clipy-app.Clipy.Database",
                                           "Thoth"]
            }

            it("Debug 版の名前は、どれもリリース版と重ならない") {
                expect(Set(names(debug)).isDisjoint(with: names(release))) == true
            }

            it("Debug 版として動いているとき、実際に使う保存先はすべて Debug 版のもの") {
                expect(Constants.Storage.current.isDebugBuild) == true
                expect(SecureMenuService().keychainService) == debug.secureMenuKeychainService
                expect(AppKeyStore.keychainServiceName) == debug.databaseKeychainService
                expect(AppKeyStore.legacyKeychainServiceName) == debug.legacyDatabaseKeychainService
                expect(DebugLog.shared.directory.lastPathComponent) == debug.logFolderName
                expect(LibraryProvider.defaultDirectory.lastPathComponent) == "io.github.boyaki-machine.Thoth.debug"
                expect(CPYUtilities.applicationSupportFolder().hasSuffix("/ThothDEBUG")) == true
            }
        }
    }
}
