import Foundation
import Quick
import Nimble
@testable import Thoth

// 履歴の上限超過で消す範囲の判定（DataCleanService.overflowCutoff、純粋関数）。
// 境界の時刻より古い履歴だけを消すので、上限件目と同じ時刻の履歴は残る。
class DataCleanServiceSpec: QuickSpec {
    override class func spec() {
        describe("上限を超えた履歴の境界") {
            it("件数が上限以下なら、何も消さない") {
                expect(DataCleanService.overflowCutoff(updateTimesNewestFirst: [30, 20, 10], maxHistorySize: 3)) == nil
                expect(DataCleanService.overflowCutoff(updateTimesNewestFirst: [], maxHistorySize: 3)) == nil
            }

            it("上限を超えると、上限件目の時刻を境界にする（それより古いものを消す）") {
                expect(DataCleanService.overflowCutoff(updateTimesNewestFirst: [50, 40, 30, 20, 10], maxHistorySize: 2)) == 40
            }

            it("上限件目と同じ時刻の履歴があっても、境界はその時刻のまま（同じ時刻のものは残る）") {
                expect(DataCleanService.overflowCutoff(updateTimesNewestFirst: [30, 20, 20, 10], maxHistorySize: 2)) == 20
            }

            // 以前は上限 0 で履歴があると配列の範囲外を読んで落ちていた
            it("上限が 0 以下なら、何も消さず落ちもしない") {
                expect(DataCleanService.overflowCutoff(updateTimesNewestFirst: [30, 20], maxHistorySize: 0)) == nil
                expect(DataCleanService.overflowCutoff(updateTimesNewestFirst: [30, 20], maxHistorySize: -1)) == nil
            }
        }

        describe("孤児の .data の掃除") {
            var directory: URL!

            beforeEach {
                directory = FileManager.default.temporaryDirectory.appendingPathComponent("ThothClean-\(UUID().uuidString)", isDirectory: true)
                try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                ["used.data", "orphan.data", "other.txt"].forEach {
                    FileManager.default.createFile(atPath: directory.appendingPathComponent($0).path, contents: Data())
                }
            }
            afterEach {
                AppEnvironment.popLast()
                try? FileManager.default.removeItem(at: directory)
            }

            func clean(references: [ClipReference]?) -> Set<String> {
                AppEnvironment.push(historyStore: ReferencesOnlyStore(references), isLibraryUsable: true)
                DataCleanService().cleanDatasNow(directory: directory.path)
                return Set((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [])
            }

            it("どの履歴からも参照されていない .data だけを消す") {
                expect(clean(references: [ClipReference(updateTime: 1, dataPath: "/old/used.data")])) == ["used.data", "other.txt"]
            }

            it("履歴を読み出せないときは、何も消さない") {
                expect(clean(references: nil)) == ["used.data", "orphan.data", "other.txt"]
            }
        }
    }
}

/// 掃除が見る一覧だけを返す保存層
private final class ReferencesOnlyStore: HistoryStore {
    private let references: [ClipReference]?
    var isEmpty: Bool { references?.isEmpty ?? true }

    init(_ references: [ClipReference]?) { self.references = references }

    func clipReferences() -> [ClipReference]? { references }
    func clipID(forContentHash hash: String) -> String { hash }
    func clips(ascending: Bool) -> [ClipRecord] { [] }
    func clip(id: String) -> ClipRecord? { nil }
    func upsert(_ clip: ClipRecord, thumbnail: Data?) {}
    func thumbnail(forClipID id: String) -> Data? { nil }
    func deleteClip(id: String) -> ClipRecord? { nil }
    func deleteAllClips() -> [ClipRecord] { [] }
    func deleteClips(olderThan updateTime: Int) -> [ClipRecord] { [] }
}
