//
//  ClipService.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Econa77 on 2016/11/17.
//
//  Copyright © 2015-2018 Clipy Project.
//

import Foundation
import Cocoa
import RxSwift
import RxCocoa
import os

/// クリップボードの監視と履歴の保存・削除を担うサービス。
///
/// ## 監視方式
/// NSPasteboard には変更通知 API が無いため、changeCount を 100ms 間隔で
/// ポーリングして変化を検出する（.utility QoS の直列スケジューラ上）。
///
/// ## 保存の流れ
/// changeCount 変化 → create()（除外判定・型フィルタ）→ save()：
/// 重複判定・サムネイル生成・NSKeyedArchiver シリアライズ・ファイル書き込み・
/// 保存層（HistoryStore）への追加のすべてを専用直列キュー（saveQueue）で行い、メインスレッドを塞がない。
/// クリップ本体（.data）は ClipDataStore が AES-GCM で暗号化して保存する。
///
/// ## 履歴に保存しないもの
/// - 秘匿マーカー（org.nspasteboard.ConcealedType 等）付きのコピー
/// - 除外アプリが最前面のときのコピー
/// - 保存対象外の型のみのコピー・空文字列
/// - 暗号鍵が無い起動中のコピー（`blockRecording`。平文で残さない）
final class ClipService {

    // MARK: - Properties
    fileprivate var cachedChangeCount = BehaviorRelay<Int>(value: 0)
    fileprivate var storeTypes = [String: NSNumber]()
    // changeCount の読み取りは極めて軽量なため、常駐ポーリングは .utility で十分
    // （体感遅延は最大でもポーリング間隔の 100ms のまま）
    // 起きるタイミングをほかの処理とまとめられるように、少しの遅れを許して電力を抑える
    fileprivate let scheduler = SerialDispatchQueueScheduler(qos: .utility, leeway: .milliseconds(30))
    fileprivate let lock = NSRecursiveLock(name: "io.github.boyaki-machine.Thoth.ClipUpdatable")
    fileprivate var disposeBag = DisposeBag()
    // アーカイブ・サムネイル生成・ファイル書き込みをメインスレッドから逃すための直列キュー
    fileprivate let saveQueue = DispatchQueue(label: "io.github.boyaki-machine.Thoth.ClipSave", qos: .userInitiated)

    /// 暗号鍵が無く、コピー履歴を記録できない起動か（`lock` の中で触る）
    private var isRecordingBlocked = false
    /// 記録できないコピーがあったときに、メインスレッドで呼ばれる
    private var onRecordingBlocked: (() -> Void)?

    /// この起動ではコピー履歴を記録しない。記録するはずだったコピーのたびに `handler` を呼ぶ
    func blockRecording(notifying handler: @escaping () -> Void) {
        lock.lock(); defer { lock.unlock() }
        isRecordingBlocked = true
        onRecordingBlocked = handler
    }

    /// 保存対象の型を設定する（テスト用。本番は startMonitoring が設定を監視する）
    func setStoreTypesForTesting(_ types: [String: NSNumber]) {
        lock.lock(); defer { lock.unlock() }
        storeTypes = types
    }

    /// 履歴に取り込まない changeCount。取り込みの処理（`lock`）を待たずに書けるように、別のロックで守る
    private let ignoredChangeCount = OSAllocatedUnfairLock<Int?>(initialState: nil)

    // MARK: - Clips
    /// クリップボードのポーリング監視と保存対象型の設定監視を開始する
    func startMonitoring() {
        disposeBag = DisposeBag()
        // Pasteboard observe timer
        Observable<Int>.interval(.milliseconds(100), scheduler: scheduler)
            .map { _ in NSPasteboard.general.changeCount }
            .withLatestFrom(cachedChangeCount.asObservable()) { ($0, $1) }
            .filter { $0 != $1 }
            .subscribe(onNext: { [weak self] changeCount, _ in
                self?.cachedChangeCount.accept(changeCount)
                guard self?.isIgnored(changeCount) == false else { return }
                self?.create(from: .general)
            })
            .disposed(by: disposeBag)
        // Store types
        AppEnvironment.current.defaults.rx
            .observe([String: NSNumber].self, Constants.UserDefaults.storeTypes)
            .compactMap { $0 }
            .asDriver(onErrorDriveWith: .empty())
            .drive(onNext: { [weak self] types in
                // create() はポーリングのスレッドで読むので、同じロックの中で書き換える
                guard let self = self else { return }
                self.lock.lock(); defer { self.lock.unlock() }
                self.storeTypes = types
            })
            .disposed(by: disposeBag)
    }

    /// 全履歴を削除する（サムネイルは履歴と一緒に消える。.data ファイルも消す）
    func clearAll() {
        // 保存待ちのクリップが消去の後に残らないよう、保存と同じキューで消す
        performAfterPendingSaves {
            AppEnvironment.current.historyStore.deleteAllClips()
            // Delete writed datas
            AppEnvironment.current.dataCleanService.cleanDatasNow()
        }
    }

    /// 保存待ちをすべて終えてから、保存と同じ直列キューで `work` を実行する
    func performAfterPendingSaves(_ work: @escaping () -> Void) {
        saveQueue.async(execute: work)
    }

    /// 指定クリップを履歴から削除する（サムネイルも一緒に消える）
    func delete(clipID: String) {
        AppEnvironment.current.historyStore.deleteClip(id: clipID)
    }

    /// 次に起きるクリップボードの変化を 1 回だけ取り込まない。
    /// 自分自身の書き込みを履歴に再取り込みしないためのフックで、**書き込みの直前に**呼ぶ。
    /// 番号で覚えるので、書き込みの前後どちらで監視が動いても、ほかのコピーを取りこぼさない
    func ignoreNextChange(of pasteboard: NSPasteboard = .general) {
        let next = pasteboard.changeCount + 1
        ignoredChangeCount.withLock { $0 = next }
    }

    /// `ignoreNextChange()` で指定された変化か
    func isIgnored(_ changeCount: Int) -> Bool {
        return ignoredChangeCount.withLock { $0 == changeCount }
    }

}

// MARK: - Create Clip
extension ClipService {
    /// 秘匿・一時・自動生成マーカー（nspasteboard.org 規約）を含むコピーは
    /// 履歴に保存してはならない。Clipy 自身のセキュアメニュー出力や、
    /// 他のパスワードマネージャーからのコピーがこれに該当する。
    static func shouldExcludeFromHistory(types: [NSPasteboard.PasteboardType]) -> Bool {
        let excludedTypes: Set<NSPasteboard.PasteboardType> = [Constants.Pasteboard.concealedType,
                                                               Constants.Pasteboard.transientType,
                                                               Constants.Pasteboard.autoGeneratedType]
        return types.contains { excludedTypes.contains($0) }
    }

    /// クリップボードの変化を履歴に取り込む（監視スレッドから呼ばれる）
    func create(from pasteboard: NSPasteboard) {
        lock.lock(); defer { lock.unlock() }

        let changeCount = pasteboard.changeCount
        // Store types
        if !storeTypes.values.contains(NSNumber(value: true)) { return }
        // Pasteboard types
        // 秘匿マーカー付きのコピーは履歴に残さない
        if Self.shouldExcludeFromHistory(types: pasteboard.types ?? []) { return }
        let types = self.types(with: pasteboard)
        if types.isEmpty { return }

        // Excluded application
        guard !AppEnvironment.current.excludeAppService.frontProcessIsExcludedApplication() else { return }
        // Special applications
        guard !AppEnvironment.current.excludeAppService.copiedProcessIsExcludedApplications(pasteboard: pasteboard) else { return }

        // 本来なら記録するコピーだけを知らせる（秘匿値や除外アプリのコピーは、鍵があっても記録しない）
        if isRecordingBlocked {
            if let handler = onRecordingBlocked { DispatchQueue.main.async(execute: handler) }
            return
        }

        // Create data
        let data = CPYClipData(pasteboard: pasteboard, types: types)
        // 読んでいる間に差し替わっていたら捨てる。秘匿マーカーを確かめたものとは別の内容（パスワードなど）を
        // 読んだおそれがある。新しい内容は次のポーリングで確かめ直す
        guard pasteboard.changeCount == changeCount else { return }
        save(with: data)
    }

    func create(with image: NSImage) {
        lock.lock(); defer { lock.unlock() }

        if isRecordingBlocked { return }
        // Create only image data
        let data = CPYClipData(image: image)
        save(with: data)
    }

    fileprivate func save(with data: CPYClipData) {
        // 重複判定からアーカイブ生成・ファイル書き込みまでを専用の直列キューに
        // まとめて逃がし、ポーリングスレッドを重い処理でブロックしない
        saveQueue.async {
            let historyStore = AppEnvironment.current.historyStore
            // 画像クリップの場合 hash 計算に TIFF エンコードを伴うため一度だけ計算する
            let dataHash = data.hash
            // Copy already copied history
            let isCopySameHistory = AppEnvironment.current.defaults.bool(forKey: Constants.UserDefaults.copySameHistory)
            if historyStore.clip(id: historyStore.clipID(forContentHash: "\(dataHash)")) != nil, !isCopySameHistory { return }

            // Don't save empty string history
            if data.isOnlyStringType && data.stringValue.isEmpty { return }

            // Overwrite same history
            let isOverwriteHistory = AppEnvironment.current.defaults.bool(forKey: Constants.UserDefaults.overwriteSameHistory)
            // 上書きしない設定では、ほかの履歴と重ならない値にする
            let savedHash = isOverwriteHistory ? "\(dataHash)" : UUID().uuidString

            // Saved time and path
            let unixTime = Int(Date().timeIntervalSince1970)
            let savedPath = CPYUtilities.applicationSupportFolder() + "/\(NSUUID().uuidString).data"
            let clip = ClipRecord(id: historyStore.clipID(forContentHash: savedHash),
                                  dataPath: savedPath,
                                  title: data.stringValue[0...10000],
                                  primaryType: data.primaryType?.rawValue ?? "",
                                  updateTime: unixTime,
                                  hasThumbnail: false,
                                  isColorCode: data.colorCodeImage != nil)
            // サムネイル（画像・カラープレビュー）は縮小した PNG にして、保存層が暗号化して持つ
            let thumbnail = ClipThumbnail.pngData(for: data)
            // Save history and .data file（.data は ClipDataStore が AES-GCM で暗号化する）
            if CPYUtilities.prepareSaveToPath(CPYUtilities.applicationSupportFolder()) {
                let archiveData = try? NSKeyedArchiver.archivedData(withRootObject: data, requiringSecureCoding: false)
                let archived = archiveData.map { ClipDataStore.shared.write($0, toPath: savedPath) } ?? false
                if archived {
                    historyStore.upsert(clip, thumbnail: thumbnail)
                }
            }
        }
    }

    private func types(with pasteboard: NSPasteboard) -> [NSPasteboard.PasteboardType] {
        let types = pasteboard.types?.filter { canSave(with: $0) } ?? []
        return NSOrderedSet(array: types).array as? [NSPasteboard.PasteboardType] ?? []
    }

    private func canSave(with type: NSPasteboard.PasteboardType) -> Bool {
        let dictionary = CPYClipData.availableTypesDictinary
        guard let value = dictionary[type] else { return false }
        guard let number = storeTypes[value] else { return false }
        return number.boolValue
    }
}
