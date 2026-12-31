//
//  CPYPreferencesWindowController.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Econa77 on 2016/02/25.
//
//  Copyright © 2015-2018 Clipy Project.
//

import Cocoa
import KeyHolder

/// 環境設定の画面（左側の並び順）
enum PreferencePane: Int, CaseIterable {
    case general, history, menu, shortcuts, exclude, secureInfo, beta, about

    var title: String {
        switch self {
        case .general:   return L10n.prefGeneral
        case .history:   return L10n.history
        case .menu:      return L10n.prefMenu
        case .shortcuts: return L10n.prefShortcuts
        case .exclude:   return L10n.prefExclude
        case .secureInfo: return L10n.prefSecureInfo
        case .beta:      return L10n.prefBeta
        case .about:     return L10n.prefAbout
        }
    }

    var symbolName: String {
        switch self {
        case .general:   return "gearshape"
        case .history:   return "clock"
        case .menu:      return "text.alignleft"
        case .shortcuts: return "keyboard"
        case .exclude:   return "nosign"
        case .secureInfo: return "lock.shield"
        case .beta:      return "flask"
        case .about:     return "info.circle"
        }
    }

    /// 切り替えるキー（⌘ と一緒に押す数字）
    var digit: Int { rawValue + 1 }

    func makeViewController() -> PreferencePaneViewController {
        switch self {
        case .general:   return CPYGeneralPreferenceViewController()
        case .history:   return CPYHistoryPreferenceViewController()
        case .menu:      return CPYMenuPreferenceViewController()
        case .shortcuts: return CPYShortcutsPreferenceViewController()
        case .exclude:   return CPYExcludeAppPreferenceViewController()
        case .secureInfo: return CPYSecureInfoPreferenceViewController()
        case .beta:      return CPYBetaPreferenceViewController()
        case .about:     return CPYAboutPreferenceViewController()
        }
    }
}

/// 環境設定のキー操作の判定（純粋関数だけを置く。ウィンドウ無しで確かめられる）
enum PreferencesKeyAction: Equatable {
    case close
    case select(PreferencePane)

    /// ショートカット記録中のキーは記録に使う（Esc は記録の取り消し）ので、何もしない
    static func action(keyCode: UInt16, characters: String?, flags: NSEvent.ModifierFlags,
                       isRecordingShortcut: Bool) -> PreferencesKeyAction? {
        guard !isRecordingShortcut else { return nil }
        let modifiers = flags.intersection([.command, .shift, .option, .control])
        if keyCode == 53, modifiers.isEmpty { return .close }
        guard modifiers == .command, let digit = characters.flatMap(Int.init),
              let pane = PreferencePane.allCases.first(where: { $0.digit == digit }) else { return nil }
        return .select(pane)
    }
}

final class CPYPreferencesWindowController: NSWindowController {

    // MARK: - Properties
    static let sharedController = CPYPreferencesWindowController()

    let contentController = PreferencesViewController()
    /// 画面を切り替えると first responder が変わり cancelOperation がここまで届かなくなるため、
    /// Esc と ⌘1–8 はウィンドウ限定のローカルキーモニタで処理する
    private var keyMonitor: Any?

    // MARK: - Initialize
    init() {
        let window = NSWindow(contentViewController: contentController)
        window.title = L10n.prefWindowTitle
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.collectionBehavior = .canJoinAllSpaces
        super.init(window: window)
        window.delegate = self
        window.center()
        installKeyMonitor()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        window?.makeKeyAndOrderFront(self)
    }

    // MARK: - Keyboard
    private func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, let window = self.window, event.window === window else { return event }
            let action = PreferencesKeyAction.action(keyCode: event.keyCode, characters: event.charactersIgnoringModifiers,
                                                     flags: event.modifierFlags,
                                                     isRecordingShortcut: window.isRecordingShortcut)
            switch action {
            case .close:             self.close()
            case .select(let pane):  self.contentController.select(pane)
            case nil:                return event
            }
            return nil
        }
    }
}

// MARK: - NSWindow Delegate
extension CPYPreferencesWindowController: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        // 入力途中の件数などを確定させる
        if let window = window, !window.makeFirstResponder(window) {
            window.endEditing(for: nil)
        }
        NSApp.deactivate()
    }
}

extension NSWindow {
    /// ショートカットの割り当て欄が、キーの入力を待っているか
    var isRecordingShortcut: Bool {
        return (firstResponder as? RecordView)?.isRecording ?? false
    }
}
