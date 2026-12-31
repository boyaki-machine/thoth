// 
//  AccessibilityService.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
// 
//  Created by Econa77 on 2018/10/03.
// 
//  Copyright © 2015-2018 Clipy Project.
//

import Foundation
import Cocoa

/// 貼り付け先のアプリ
struct PasteTarget: Equatable {
    /// 案内に表示する名前（ログには残さない）
    let name: String?
    let bundleIdentifier: String?

    /// いまキー入力が届くアプリ（最前面のアプリ）
    static func frontmost() -> PasteTarget? {
        return NSWorkspace.shared.frontmostApplication.map {
            PasteTarget(name: $0.localizedName, bundleIdentifier: $0.bundleIdentifier)
        }
    }
}

/// 貼り付け（⌘V・キー入力の送出）の許可の状態
enum PastePermission: Equatable {
    case granted
    /// Thoth がまったく許可されていない
    case missing
    /// 許可されたアプリはあるが、この貼り付け先は含まれない（macOS 27.3 以降の「アプリを選択」）
    case targetNotAllowed
}

/// OS への権限の問い合わせ。テストで差し替えられるように分けている
struct PastePermissionSystem {
    enum Scope: Equatable {
        case app(bundleIdentifier: String)
        case allApplications
    }

    /// 権限があるか。**macOS 27.3 以降は、1 つでもアプリを許可していれば true になる**。
    /// 引数が true なら、無いときに OS の確認を出す
    var isTrusted: (_ isPrompt: Bool) -> Bool
    /// 指定した相手を操作できるか（macOS 27.3 以降）。アプリ単位の許可が無い OS では nil。
    var canControl: ((_ scope: Scope) -> Bool)?
    /// 「最初に尋ねる」のアプリなら、OS に確認を出させる（拒否されているアプリでは何も起きない）
    var askIfNeeded: () -> Void = {}
    /// OS の確認が表示されているか
    var isAsking: () -> Bool = { false }

    static var live: PastePermissionSystem {
        return PastePermissionSystem(isTrusted: { isPrompt in
            AXIsProcessTrustedWithOptions([promptKey: isPrompt] as CFDictionary)
        }, canControl: liveCanControl, askIfNeeded: {
            // 相手への AX の問い合わせが、確認を出すきっかけになる
            _ = CallerAppActivator.focusedApplicationProcessIdentifier()
        }, isAsking: {
            isShowingWindow(ofBundleIdentifier: "com.apple.accessibility.universalAccessAuthWarn")
        })
    }

    /// 「最初に尋ねる」かどうかを調べる API は無いため、確認を出す OS のアプリのウィンドウで判断する。
    /// 名前が変わって見つからなくなっても、Thoth の案内も並んで出るだけで済む
    private static func isShowingWindow(ofBundleIdentifier bundleIdentifier: String) -> Bool {
        let owners = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).map { $0.processIdentifier }
        guard !owners.isEmpty,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return false }
        return windows.contains { ($0[kCGWindowOwnerPID as String] as? pid_t).map(owners.contains) ?? false }
    }

    private static var promptKey: String { kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String }

    private static var liveCanControl: ((Scope) -> Bool)? {
        // 定数は macOS 27.3 の SDK（Xcode 27.3 = Swift 6.4.4）にしか無い。
        // それより古い Xcode を使う CI の解析でもビルドできるように分ける
        #if compiler(>=6.4.4)
        guard #available(macOS 27.3, *) else { return nil }
        return { scope in
            let target: String
            switch scope {
            case .app(let bundleIdentifier): target = bundleIdentifier
            case .allApplications: target = kAXTrustedCheckTargetAllApplications as String
            }
            let options = [kAXTrustedCheckOptionTargetBundleIdentifier as String: target]
            return AXIsProcessTrustedWithOptions(options as CFDictionary)
        }
        #else
        return nil
        #endif
    }
}

/// 他のアプリを操作する権限（CGEvent によるペースト・直接タイプ・vim キー変換に必須）の
/// 確認と、設定方法の案内を行うサービス。
///
/// 権限の名前は macOS 27.3 から「システムとアプリの保護の上書き」、それより前は「アクセシビリティ」。
/// 許可は使っている間にも変わるため、結果を覚えずに毎回調べる
final class AccessibilityService {

    private let system: PastePermissionSystem
    private let presentGuide: (PermissionGuide) -> Void
    private let askDetectionTimeout: TimeInterval

    /// - Parameter askDetectionTimeout: OS の確認が出るのを待つ上限（実測では 0.6〜0.8 秒で出る）
    init(system: PastePermissionSystem = .live,
         askDetectionTimeout: TimeInterval = 1.2,
         presentGuide: @escaping (PermissionGuide) -> Void = { PermissionGuidePanel.present($0) }) {
        self.system = system
        self.askDetectionTimeout = askDetectionTimeout
        self.presentGuide = presentGuide
    }
}

// MARK: - Permission
extension AccessibilityService {
    /// アプリ単位で許可を選べる OS か（macOS 27.3 以降）
    var supportsPerAppPermission: Bool { system.canControl != nil }

    /// 権限があるか（macOS 27.3 以降は、1 つでもアプリが許可されていれば true）
    var isTrusted: Bool { system.isTrusted(false) }

    /// すべてのアプリを操作できるか
    var isTrustedForAllApplications: Bool {
        guard isTrusted else { return false }
        return system.canControl?(.allApplications) ?? true
    }

    /// `target` へ貼り付けられるか
    func pastePermission(for target: PasteTarget?,
                         ownBundleIdentifier: String? = Bundle.main.bundleIdentifier) -> PastePermission {
        guard isTrusted else { return .missing }
        guard let canControl = system.canControl else { return .granted }
        guard let bundleIdentifier = target?.bundleIdentifier else {
            // 相手を特定できない（バンドル ID の無いアプリなど）ときは、全体の許可が要る
            return canControl(.allApplications) ? .granted : .targetNotAllowed
        }
        // Thoth 自身のウィンドウへの貼り付けに、他のアプリの許可は要らない
        if bundleIdentifier == ownBundleIdentifier { return .granted }
        return canControl(.app(bundleIdentifier: bundleIdentifier)) ? .granted : .targetNotAllowed
    }

    /// 貼り付けられなかった理由と対処を案内する（どのスレッドから呼んでもよい）
    func showGuide(for permission: PastePermission, target: PasteTarget?) {
        switch permission {
        case .granted: return
        case .missing: DispatchQueue.main.async { [presentGuide] in presentGuide(.pasteBlocked) }
        case .targetNotAllowed:
            let target = target ?? PasteTarget(name: nil, bundleIdentifier: nil)
            DispatchQueue.main.async { self.guideUnlessAsked(for: target) }
        }
    }

    /// 「最初に尋ねる」のアプリでは OS が確認を出すので、案内を重ねない。
    /// 許可されたら、クリップボードに残した値を貼り付けられることだけを伝える
    private func guideUnlessAsked(for target: PasteTarget) {
        system.askIfNeeded()
        CallerAppActivator.waitUntil(system.isAsking, timeout: askDetectionTimeout, interval: 0.05, completion: { [self] isAsking in
            if isAsking {
                tellWhenAllowed(target, changeCount: NSPasteboard.general.changeCount)
            } else {
                presentGuide(.targetNotAllowed(target))
            }
        })
    }

    /// OS の確認に答えるのを待ち、許可されたら伝える。断られたときは、利用者が選んだことなので何も出さない
    private func tellWhenAllowed(_ target: PasteTarget, changeCount: Int) {
        CallerAppActivator.waitUntil({ [system] in !system.isAsking() }, timeout: 600, interval: 0.2, completion: { [self] isAnswered in
            guard isAnswered else { return }
            // 答えが判定に反映されるまで少し待つ
            let isAllowed = { [self] in pastePermission(for: target) == .granted }
            CallerAppActivator.waitUntil(isAllowed, timeout: askDetectionTimeout, interval: 0.1, completion: { [presentGuide] isAllowed in
                // 値が時間切れで消えた・別のものをコピーしたなら「貼り付けられる」とは言わない
                guard isAllowed, NSPasteboard.general.changeCount == changeCount else { return }
                presentGuide(.targetAllowed(target))
            })
        })
    }

    /// 起動時に、権限が無ければ用途と設定方法を案内する
    func showGuideIfMissing() {
        guard !isTrusted else { return }
        DispatchQueue.main.async { [presentGuide] in presentGuide(.initialSetup) }
    }

    /// 権限を設定する画面を開く
    func openSettings() {
        // 27.3 より前は、確認を出すと一覧に Thoth が加わり、オンにするだけで済む
        if !supportsPerAppPermission { _ = system.isTrusted(true) }
        // 27.3 以降も同じ指定で「システムとアプリの保護の上書き」を開く（Privacy_AccessibilityApps は支援技術用）
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }
}
