//
//  CallerAppActivator.swift
//
//  Thoth
//
//  パネルで選んだ値を貼り付ける前に、貼り付け先のアプリを前面へ戻す
//

import Cocoa

/// パネル（履歴・セキュアアイテム）で選んだ値を貼り付ける前に、貼り付け先のアプリを前面へ戻す。
///
/// 選択パネルは Thoth を前面にしないので、貼り付け先はふつう前面のまま。ただし表示中のキー入力は
/// パネルが受け取っており、Thoth のウィンドウから開いたときや認証ダイアログを挟んだときは前面も
/// 変わっていることがあるため、選択後は元のアプリへ戻ったのを確かめてから ⌘V やキー入力を送る。
/// `activate` は非同期で、前面化が済む前に ⌘V を送ると Thoth 自身が受け取ってビープが鳴り、
/// 貼り付けられない（戻るまでの時間はアプリや負荷で変わるため、固定の待ち時間では足りないことがある）。
///
/// **`NSWorkspace.frontmostApplication` や `NSRunningApplication.isActive` は、`activate` を要求した
/// 直後（数 ms）にもう相手を指す**（実測。実際にキー入力が届くようになるのはその後）。これだけで判定すると
/// 即座に送ってしまい、毎回貼り付けに失敗した（v1.6.1 の開発中に発生）。そこで
/// - 要求から最低 `minimumDelay` は待つ（従来の固定 0.15 秒で概ね間に合っていた）
/// - アクセシビリティ権限があれば、実際のキーボードフォーカスの持ち主（AX の focused application）が
///   相手になったことも確かめる
enum CallerAppActivator {

    /// 前面化を要求してから送るまでの最低の待ち時間
    static let minimumDelay: TimeInterval = 0.2
    /// 前面化を確かめる間隔
    static let pollInterval: TimeInterval = 0.02
    /// 前面化を待つ上限。過ぎたら諦めてそのまま送る（何もしないよりは貼り付けられる見込みがある）
    static let timeout: TimeInterval = 1.0
    /// 前面化を確かめてから送るまでの猶予（キーウィンドウとフォーカスの復元を待つ）
    static let settleDelay: TimeInterval = 0.05
    /// 戻す先が無いときに送るまでの待ち時間（NSMenu から選んだ場合など。従来と同じ）
    static let fallbackDelay: TimeInterval = 0.15

    /// 貼り付け先として扱うアプリか。Thoth 自身・終了済みのアプリは戻す先にしない
    static func isReturnTarget(processIdentifier: pid_t, isTerminated: Bool,
                               ownProcessIdentifier: pid_t = ProcessInfo.processInfo.processIdentifier) -> Bool {
        return !isTerminated && processIdentifier != ownProcessIdentifier
    }

    /// Thoth 自身が最前面のアプリか。
    ///
    /// **`NSApp.isActive` では判定できない。** Thoth を前面にしない選択パネルでも、キー入力を受け取っている間は
    /// `NSApp.isActive` が true になる（最前面のアプリは元のまま変わらない。実測）
    static var isThothFrontmost: Bool {
        return isThoth(processIdentifier: NSWorkspace.shared.frontmostApplication?.processIdentifier)
    }

    static func isThoth(processIdentifier: pid_t?,
                        ownProcessIdentifier: pid_t = ProcessInfo.processInfo.processIdentifier) -> Bool {
        return processIdentifier == ownProcessIdentifier
    }

    /// 戻す先のアプリが前面に来たか
    static func isFrontmost(frontmostProcessIdentifier: pid_t?, callerProcessIdentifier: pid_t) -> Bool {
        return frontmostProcessIdentifier == callerProcessIdentifier
    }

    /// ⌘V・キー入力を送ってよいか。
    /// - Parameters:
    ///   - elapsed: 前面化を要求してからの経過時間
    ///   - focusedProcessIdentifier: キーボードフォーカスを持つアプリ（AX）。調べられなければ nil（判定に使わない）
    static func isReadyToSend(elapsed: TimeInterval, frontmostProcessIdentifier: pid_t?,
                              focusedProcessIdentifier: pid_t?, callerProcessIdentifier: pid_t) -> Bool {
        guard elapsed >= minimumDelay,
              isFrontmost(frontmostProcessIdentifier: frontmostProcessIdentifier,
                          callerProcessIdentifier: callerProcessIdentifier) else { return false }
        guard let focused = focusedProcessIdentifier else { return true }
        return focused == callerProcessIdentifier
    }

    /// キーボードフォーカスを持つアプリ（AX の focused application）。権限が無い・調べられなければ nil
    static func focusedApplicationProcessIdentifier() -> pid_t? {
        guard AXIsProcessTrusted() else { return nil }
        let systemWide = AXUIElementCreateSystemWide()
        // 応答しないアプリがあっても待ち続けない（既定は 6 秒）
        AXUIElementSetMessagingTimeout(systemWide, 0.1)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedApplicationAttribute as CFString, &value) == .success,
              let element = value, CFGetTypeID(element) == AXUIElementGetTypeID() else { return nil }
        var pid: pid_t = 0
        // swiftlint:disable:next force_cast
        guard AXUIElementGetPid(element as! AXUIElement, &pid) == .success else { return nil }
        return pid
    }

    /// 貼り付け先として覚えておくアプリを選ぶ。ホットキーを押した時点の最前面を優先し、
    /// それが使えなければ（Thoth 自身だった等）パネルを出す時点の最前面を使う。
    ///
    /// 認証（Touch ID・パスワード）のダイアログを挟むと、パネルを出す時点の最前面は
    /// 元のアプリではなくなっていることがあるため、ホットキーの時点で覚えておく
    static func returnTarget(atHotKey hotKeyApp: NSRunningApplication?,
                             atShow showApp: NSRunningApplication?) -> NSRunningApplication? {
        return [hotKeyApp, showApp].compactMap { $0 }.first {
            isReturnTarget(processIdentifier: $0.processIdentifier, isTerminated: $0.isTerminated)
        }
    }

    /// `app` を前面へ戻し、前面に来たら（または上限まで待ったら）`perform` を呼ぶ。
    /// `app` が nil・戻す先にならない場合は、少し待ってからそのまま呼ぶ
    static func activate(_ app: NSRunningApplication?, then perform: @escaping () -> Void) {
        guard let app = app,
              isReturnTarget(processIdentifier: app.processIdentifier, isTerminated: app.isTerminated) else {
            DebugLog.shared.record(.pasteNoReturnTarget(delay: fallbackDelay))
            DispatchQueue.main.asyncAfter(deadline: .now() + fallbackDelay, execute: perform)
            return
        }
        // macOS 14 以降の協調型アクティベーション: 前面にいる Thoth が相手へ前面を譲ってから activate する。
        // （.activateIgnoringOtherApps は macOS 14 以降効果がないため指定しない）
        NSApp.yieldActivation(to: app)
        let requested = app.activate(options: [])
        let callerPID = app.processIdentifier
        let start = Date()
        DebugLog.shared.record(.pasteActivationRequested(requested: requested, accessibilityTrusted: AXIsProcessTrusted()))
        waitUntil({
            isReadyToSend(elapsed: Date().timeIntervalSince(start),
                          frontmostProcessIdentifier: NSWorkspace.shared.frontmostApplication?.processIdentifier,
                          focusedProcessIdentifier: focusedApplicationProcessIdentifier(),
                          callerProcessIdentifier: callerPID)
        }, timeout: timeout, interval: pollInterval, completion: { ready in
            let frontmostIsTarget = NSWorkspace.shared.frontmostApplication?.processIdentifier == callerPID
            let focus: DebugEvent.KeyboardFocus = focusedApplicationProcessIdentifier().map { $0 == callerPID ? .target : .other } ?? .unknown
            DebugLog.shared.record(.pasteReady(ready: ready, elapsed: Date().timeIntervalSince(start),
                                               frontmostIsTarget: frontmostIsTarget, keyboardFocus: focus))
            DispatchQueue.main.asyncAfter(deadline: .now() + settleDelay) {
                DebugLog.shared.record(.pasteSettled(
                    thothActive: NSApp.isActive,
                    frontmostIsTarget: NSWorkspace.shared.frontmostApplication?.processIdentifier == callerPID))
                perform()
            }
        })
    }

    /// `condition` が真になるか `timeout` を過ぎるまで、メインスレッドで `interval` ごとに確かめる。
    /// - Parameter completion: 条件が満たされたら true、上限まで待っても満たされなければ false
    static func waitUntil(_ condition: @escaping () -> Bool, timeout: TimeInterval, interval: TimeInterval,
                          completion: @escaping (Bool) -> Void) {
        let deadline = Date().addingTimeInterval(timeout)
        func check() {
            if condition() {
                completion(true)
            } else if Date() >= deadline {
                completion(false)
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + interval, execute: check)
            }
        }
        DispatchQueue.main.async(execute: check)
    }
}
