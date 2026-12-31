//
//  PasteService.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Econa77 on 2016/11/23.
//
//  Copyright © 2015-2018 Clipy Project.
//

import Foundation
import Cocoa
import Sauce

/// ペースト操作全般を担うサービス。
///
/// 出力経路は 3 種類:
/// - **クリップボード経由ペースト**: copyToPasteboard → CGEvent で Cmd+V 送出（paste()）
/// - **秘匿コピー**: copyConcealedToPasteboard。秘匿マーカー付きで書き込み、
///   Clipy 自身と対応クリップボードマネージャーの履歴保存を抑止。遅延クリアとセットで使う
/// - **直接タイプ**: typeString。クリップボードを一切経由せず CGEvent で 1 文字ずつ送出
///   （TOTP コードなど、いかなる履歴にも残したくない値に使用）
///
/// Cmd+V 送出と直接タイプには、貼り付け先を操作する権限（AccessibilityService）が必要。
/// 修飾キーによる動作分岐（プレーンテキストペースト・ペースト後削除）にも対応する。
final class PasteService {

    // MARK: - Properties
    fileprivate let lock = NSRecursiveLock(name: "io.github.boyaki-machine.Thoth.Pastable")
    /// 秘匿値の貼り付けのうち、まだ元の内容へ戻していないもの（メインスレッドでのみ触る）
    private var pendingConcealedRestore: (snapshot: PasteboardSnapshot, writtenChangeCount: Int)?
    /// 最後に秘匿値を書き込んだ直後の changeCount（`lock` の中で触る）
    private var concealedChangeCount: Int?

    fileprivate var isPastePlainText: Bool {
        return isModifierActionActive(Constants.Beta.pastePlainText, modifierKey: Constants.Beta.pastePlainTextModifier)
    }
    fileprivate var isDeleteHistory: Bool {
        return isModifierActionActive(Constants.Beta.deleteHistory, modifierKey: Constants.Beta.deleteHistoryModifier)
    }
    fileprivate var isPasteAndDeleteHistory: Bool {
        return isModifierActionActive(Constants.Beta.pasteAndDeleteHistory, modifierKey: Constants.Beta.pasteAndDeleteHistoryModifier)
    }

    /// 貼り付け先のアプリを返す（送る直前に呼ぶ。テストで差し替える）
    private let pasteTarget: () -> PasteTarget?

    init(pasteTarget: @escaping () -> PasteTarget? = PasteTarget.frontmost) {
        self.pasteTarget = pasteTarget
    }

    // MARK: - Modifiers
    /// 修飾キーで切り替える動作（ベータ機能）が有効で、いま修飾キーが押されているか
    private func isModifierActionActive(_ enabledKey: String, modifierKey: String) -> Bool {
        let defaults = AppEnvironment.current.defaults
        guard defaults.bool(forKey: enabledKey) else { return false }
        return isPressedModifier(defaults.integer(forKey: modifierKey))
    }

    private func isPressedModifier(_ flag: Int) -> Bool {
        let modifiers: [NSEvent.ModifierFlags] = [.command, .shift, .control, .option]
        return modifiers.indices.contains(flag) && NSEvent.modifierFlags.contains(modifiers[flag])
    }
}

// MARK: - Paste by Primary Key
extension PasteService {
    /// 履歴クリップを主キーで取得してペーストする。
    /// メニュー項目のアクション（AppDelegate）から保存層へのアクセスを分離するための入口。
    /// - Parameter actions: 選んだ時点の `pressedActions`。前面化を待ってから調べると、もう離されていることがある
    /// - Returns: クリップが見つからなかった場合 false
    @discardableResult
    func pasteClip(withPrimaryKey primaryKey: String, actions: PasteActions? = nil) -> Bool {
        guard let clip = AppEnvironment.current.historyStore.clip(id: primaryKey) else { return false }
        paste(with: clip, actions: actions)
        return true
    }

    /// スニペットを主キーで取得してペーストする。
    /// - Returns: スニペットが見つからなかった場合 false
    @discardableResult
    func pasteSnippet(withPrimaryKey primaryKey: String) -> Bool {
        guard let snippet = AppEnvironment.current.snippetStore.snippet(id: primaryKey) else { return false }
        copyToPasteboard(with: snippet.content)
        paste()
        return true
    }
}

// MARK: - Copy
extension PasteService {
    /// 修飾キーで切り替わる貼り付け時の動作
    struct PasteActions: Equatable {
        var plainText = false
        var delete = false
        var pasteAndDelete = false
    }

    /// いま押されている修飾キーで決まる動作（メインスレッドから呼ぶ）
    var pressedActions: PasteActions {
        return PasteActions(plainText: isPastePlainText, delete: isDeleteHistory, pasteAndDelete: isPasteAndDeleteHistory)
    }

    /// クリップをクリップボードへ書き込んでペーストする。
    /// アンアーカイブ（画像等は数 MB 規模）はバックグラウンドで行い UI をブロックしない。
    /// 修飾キーの押下状態に応じてプレーンテキスト化・履歴削除も行う
    /// - Parameter actions: 省略時はいまの修飾キーの状態から決める（テストでは直接指定する）
    func paste(with clip: ClipRecord, actions: PasteActions? = nil) {
        let dataPath = clip.dataPath
        let clipID = clip.id

        // Handling modifier actions（NSEvent.modifierFlags は呼び出し元スレッドで評価する）
        let actions = actions ?? pressedActions

        // 大きなクリップ（画像・RTF 等）のファイル読み込みとアンアーカイブは
        // 時間がかかるため、バックグラウンドで実行してメニュー選択直後の UI ブロックを避ける
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }

            // Paste history
            if actions.plainText || !actions.delete || actions.pasteAndDelete {
                guard let data = ClipDataStore.shared.readClip(fromPath: dataPath) else { return }
                // 履歴へ再取り込みしないための印。**書き込みの直前に**付ける。読み込みの前に付けると、
                // 読み込みの間（100ms 以上）に監視が食い違いを検知して印が消え、削除したはずのクリップが戻る。
                // 読み込みに失敗したときも、次の本物のコピーを取りこぼさない
                if actions.pasteAndDelete {
                    AppEnvironment.current.clipService.ignoreNextChange()
                }
                if actions.plainText {
                    self.copyToPasteboard(with: data.stringValue)
                } else {
                    self.copyToPasteboard(with: data)
                }
                self.paste()
            }
            // Delete clip
            if actions.delete || actions.pasteAndDelete {
                DispatchQueue.main.async {
                    AppEnvironment.current.clipService.delete(clipID: clipID)
                }
            }
        }
    }

    /// 文字列を通常のコピーとしてクリップボードへ書き込む（履歴にも保存される）。
    /// 秘匿情報には copyConcealedToPasteboard を使うこと
    func copyToPasteboard(with string: String) {
        lock.lock(); defer { lock.unlock() }

        let pasteboard = NSPasteboard.general
        pasteboard.declareTypes([.deprecatedString], owner: nil)
        pasteboard.setString(string, forType: .deprecatedString)
    }

    /// 秘匿マーカー（org.nspasteboard.ConcealedType / TransientType）付きで
    /// ペーストボードへ書き込む。セキュアメニューの値など「履歴に残してはならない」
    /// 文字列のコピーには必ずこちらを使うこと。
    ///
    /// マーカーにより Clipy 自身のクリップボード監視（ClipService）と、
    /// 同規約に対応した他のクリップボードマネージャーの双方が履歴保存をスキップする。
    func copyConcealedToPasteboard(with string: String, to pasteboard: NSPasteboard = .general) {
        lock.lock(); defer { lock.unlock() }

        pasteboard.declareTypes([.deprecatedString,
                                 Constants.Pasteboard.concealedType,
                                 Constants.Pasteboard.transientType], owner: nil)
        pasteboard.setString(string, forType: .deprecatedString)
        // マーカー型は「型が存在すること」自体が意味を持つ。値は空文字でよい
        pasteboard.setString("", forType: Constants.Pasteboard.concealedType)
        pasteboard.setString("", forType: Constants.Pasteboard.transientType)
        concealedChangeCount = pasteboard.changeCount
    }

    /// 終了の前に、クリップボードに残っている秘匿値を片付ける（メインスレッドから呼ぶ）。
    /// 遅延クリアや復元は終了すると動かないので、そのままだと秘匿値が残り続ける。
    /// その後に別のコピーがあれば何もしない
    func clearConcealedBeforeTermination(of pasteboard: NSPasteboard = .general) {
        lock.lock(); defer { lock.unlock() }

        guard let concealedChangeCount = concealedChangeCount, pasteboard.changeCount == concealedChangeCount else { return }
        if let pending = pendingConcealedRestore, pending.writtenChangeCount == concealedChangeCount {
            pending.snapshot.restore(to: pasteboard)
        } else {
            pasteboard.clearContents()
        }
    }

    /// 一定時間後にペーストボードをクリアする。ただしその間にユーザーが別の内容を
    /// コピーしていた場合（changeCount が変化していた場合）は何もしない。
    /// 秘匿コピーの後始末として copyConcealedToPasteboard とセットで使う。
    func scheduleConcealedClear(after delay: TimeInterval = SecureSelectionContext.recencyWindow) {
        let changeCountAtWrite = NSPasteboard.general.changeCount
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard NSPasteboard.general.changeCount == changeCountAtWrite else { return }
            NSPasteboard.general.clearContents()
        }
    }

    /// 秘匿値を貼り付けてから、元のクリップボードへ戻すまでの時間。
    /// 貼り付け先が ⌘V を処理してクリップボードを読み終えるのを待つ
    /// （短すぎると、遅いアプリでは戻した後の内容が貼り付けられてしまう）
    static let concealedPasteRestoreDelay: TimeInterval = 2.0

    /// 秘匿値を書き込む前に控える内容を返す（メインスレッドから呼ぶ）。
    ///
    /// **前の秘匿値の貼り付けを戻す前に次を始めたときは、前回の控えをそのまま使う。**
    /// いまのクリップボード（前の秘匿値）を控えると、最後に秘匿値が「元の内容」として書き戻され、
    /// 消されないまま残る。継続ペーストで ID → パスワードと続けて選ぶと起きる
    func snapshotBeforeConcealedWrite(of pasteboard: NSPasteboard = .general) -> PasteboardSnapshot {
        if let pending = pendingConcealedRestore, pending.writtenChangeCount == pasteboard.changeCount {
            return pending.snapshot
        }
        return PasteboardSnapshot(pasteboard: pasteboard).removingConcealedItems()
    }

    /// 秘匿値を書き込んだことを記録する。`snapshotBeforeConcealedWrite` が次の貼り付けで使う
    func noteConcealedWrite(snapshot: PasteboardSnapshot, writtenChangeCount: Int) {
        pendingConcealedRestore = (snapshot, writtenChangeCount)
    }

    /// 秘匿値の貼り付けの後始末として、`snapshot`（書き込む前の内容）へクリップボードを戻す。
    /// その間に別のコピーがあった（changeCount が `writtenChangeCount` から変わった）場合は何もしない。
    ///
    /// 貼り付け後もクリップボードに秘匿値が残っていると、⌘V でもう一度貼り付けられてしまう。
    /// 30 秒後に消すだけだった以前の方式では、その間は残り、元のクリップボードの内容も失われていた
    func restorePasteboard(_ snapshot: PasteboardSnapshot,
                           to pasteboard: NSPasteboard = .general,
                           ifUnchangedSince writtenChangeCount: Int,
                           after delay: TimeInterval = PasteService.concealedPasteRestoreDelay,
                           completion: ((Bool) -> Void)? = nil) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            if self?.pendingConcealedRestore?.writtenChangeCount == writtenChangeCount {
                self?.pendingConcealedRestore = nil
            }
            guard pasteboard.changeCount == writtenChangeCount else {
                completion?(false)
                return
            }
            // 戻した内容を「新しいコピー」として履歴に取り込まない。
            // 先に進めておく（戻した後に進めると、その間に監視が変化を拾ったとき次の本物のコピーを取りこぼす）
            if pasteboard == NSPasteboard.general {
                AppEnvironment.current.clipService.ignoreNextChange()
            }
            snapshot.restore(to: pasteboard)
            completion?(true)
        }
    }

    /// アンアーカイブ済みデータを直接ペーストボードへ書き込む。
    /// 同じファイルを二重にアンアーカイブしないよう、paste(with:) からはこちらを使う。
    func copyToPasteboard(with data: CPYClipData) {
        lock.lock(); defer { lock.unlock() }

        let pasteboard = NSPasteboard.general
        let types = data.types
        pasteboard.declareTypes(types, owner: nil)
        types.forEach { type in
            switch type {
            case .deprecatedString:
                let pbString = data.stringValue
                pasteboard.setString(pbString, forType: .deprecatedString)
            case .deprecatedRTFD:
                guard let rtfData = data.RTFData else { return }
                pasteboard.setData(rtfData, forType: .deprecatedRTFD)
            case .deprecatedRTF:
                guard let rtfData = data.rtfDataForPasteboard else { return }
                pasteboard.setData(rtfData, forType: .deprecatedRTF)
            case .deprecatedPDF:
                guard let pdfData = data.PDF, let pdfRep = NSPDFImageRep(data: pdfData) else { return }
                pasteboard.setData(pdfRep.pdfRepresentation, forType: .deprecatedPDF)
            case .deprecatedFilenames:
                let fileNames = data.fileNames
                pasteboard.setPropertyList(fileNames, forType: .deprecatedFilenames)
            case .deprecatedURL:
                let url = data.URLs
                pasteboard.setPropertyList(url, forType: .deprecatedURL)
            case .deprecatedTIFF:
                guard let image = data.image, let imageData = image.tiffRepresentation else { return }
                pasteboard.setData(imageData, forType: .deprecatedTIFF)
            default: break
            }
        }
    }
}

// MARK: - Type (直接キー入力)
extension PasteService {

    /// クリップボードを一切経由せず、CGEvent で文字列を直接タイプする。
    /// TOTP など「OS のコピー履歴・Clipy 履歴に残したくない値」の入力に使う。
    /// `paste()` と同じく、貼り付け先を操作する権限が必要。
    /// - Returns: 送出した（送出を予約した）場合 true。権限が無い場合 false
    @discardableResult
    func typeString(_ string: String) -> Bool {
        guard !string.isEmpty else { return false }
        guard ensurePastePermission() else { return false }

        DispatchQueue.main.async {
            let source = CGEventSource(stateID: .combinedSessionState)
            source?.setLocalEventsFilterDuringSuppressionState([.permitLocalMouseEvents, .permitSystemDefinedEvents],
                                                               state: .eventSuppressionStateSuppressionInterval)
            // 1 文字ずつ keyDown/keyUp を送る。keyboardSetUnicodeString で
            // 物理キーのレイアウトに依存せず任意の文字を送出できる。
            for character in string {
                var utf16 = Array(String(character).utf16)
                guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
                      let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) else { continue }
                keyDown.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: &utf16)
                keyUp.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: &utf16)
                keyDown.post(tap: .cgAnnotatedSessionEventTap)
                keyUp.post(tap: .cgAnnotatedSessionEventTap)
            }
            DebugLog.shared.record(.pasteTyped(thothActive: NSApp.isActive))
        }
        return true
    }
}

// MARK: - Paste
extension PasteService {
    /// 貼り付け先への送出が許可されているかを、送る直前に確かめる。許可が無ければ理由と対処を案内する。
    ///
    /// 許可の無いアプリへ送っても、届かないだけでエラーにならない。送れたとみなすと、
    /// 秘匿値を消してしまい手動でも貼り付けられなくなるため、送る前に止める
    private func ensurePastePermission() -> Bool {
        let service = AppEnvironment.current.accessibilityService
        let target = pasteTarget()
        let permission = service.pastePermission(for: target)
        DebugLog.shared.record(.pastePermissionChecked(trusted: service.isTrusted,
                                                       allApplications: service.isTrustedForAllApplications,
                                                       target: permission == .granted))
        guard permission != .granted else { return true }
        DebugLog.shared.record(permission == .missing ? .pasteAccessibilityMissing : .pasteTargetNotAllowed)
        service.showGuide(for: permission, target: target)
        return false
    }

    /// CGEvent で Cmd+V を送出し、最前面アプリにペーストさせる。
    /// 「ペーストコマンドを入力する」設定が無効の場合は何もしない
    /// - Returns: Cmd+V を送出した（送出を予約した）場合 true。設定が無効・権限が無い場合 false
    @discardableResult
    func paste() -> Bool {
        guard AppEnvironment.current.defaults.bool(forKey: Constants.UserDefaults.inputPasteCommand) else {
            DebugLog.shared.record(.pasteCommandDisabled)
            return false
        }
        guard ensurePastePermission() else { return false }

        let vKeyCode = Sauce.shared.keyCode(for: .v)
        DispatchQueue.main.async {
            let source = CGEventSource(stateID: .combinedSessionState)
            // Disable local keyboard events while pasting
            source?.setLocalEventsFilterDuringSuppressionState([.permitLocalMouseEvents, .permitSystemDefinedEvents], state: .eventSuppressionStateSuppressionInterval)
            // Press Command + V
            let keyVDown = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: true)
            keyVDown?.flags = .maskCommand
            // Release Command + V
            let keyVUp = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: false)
            keyVUp?.flags = .maskCommand
            // Post Paste Command
            keyVDown?.post(tap: .cgAnnotatedSessionEventTap)
            keyVUp?.post(tap: .cgAnnotatedSessionEventTap)
            DebugLog.shared.record(.pastePosted(keyCode: Int(vKeyCode), thothActive: NSApp.isActive))
        }
        return true
    }
}

// MARK: - PasteboardSnapshot
/// クリップボードの内容（全アイテム・全型のデータ）の控え。
/// 秘匿値を貼り付ける間だけクリップボードを借り、終わったら元へ戻すために使う
struct PasteboardSnapshot {
    /// アイテムごとの（型, データ）。型の並び（優先順）を保つため辞書にしない
    let items: [[(type: NSPasteboard.PasteboardType, data: Data)]]

    init(pasteboard: NSPasteboard) {
        items = (pasteboard.pasteboardItems ?? []).map { item in
            item.types.compactMap { type in
                item.data(forType: type).map { (type: type, data: $0) }
            }
        }
        .filter { !$0.isEmpty }
    }

    private init(items: [[(type: NSPasteboard.PasteboardType, data: Data)]]) {
        self.items = items
    }

    var isEmpty: Bool { items.isEmpty }

    /// 秘匿・一時のマーカーが付いたアイテムを除いた控えを返す。
    /// 他のパスワードマネージャーがコピーした値を、その期限切れの消去のあとまで書き戻さない
    func removingConcealedItems() -> PasteboardSnapshot {
        let markers: Set<NSPasteboard.PasteboardType> = [Constants.Pasteboard.concealedType, Constants.Pasteboard.transientType]
        return PasteboardSnapshot(items: items.filter { entries in !entries.contains { markers.contains($0.type) } })
    }

    /// 控えた内容でクリップボードを置き換える。控えが空ならクリアだけ行う
    func restore(to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        let restored = items.map { entries -> NSPasteboardItem in
            let item = NSPasteboardItem()
            entries.forEach { item.setData($0.data, forType: $0.type) }
            return item
        }
        guard !restored.isEmpty else { return }
        pasteboard.writeObjects(restored)
    }
}
