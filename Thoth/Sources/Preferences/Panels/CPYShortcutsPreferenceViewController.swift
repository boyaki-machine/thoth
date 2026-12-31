//
//  CPYShortcutsPreferenceViewController.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Econa77 on 2016/02/26.
//
//  Copyright © 2015-2018 Clipy Project.
//

import Cocoa
import KeyHolder
import Magnet

/// 環境設定「ショートカット」。
/// どのアプリからでも使えるキーの割り当てと、画面の中で使うキーの一覧
final class CPYShortcutsPreferenceViewController: PreferencePaneViewController {

    // MARK: - Global Keys

    /// 割り当てを変えられるキー
    enum GlobalKey: CaseIterable {
        case main, history, snippet, secure, clearHistory

        var title: String {
            switch self {
            case .main:         return L10n.prefKeyMain
            case .history:      return L10n.sectionCopyHistory
            case .snippet:      return L10n.snippet
            case .secure:       return L10n.prefKeySecure
            case .clearHistory: return L10n.clearHistory
            }
        }

        var keyCombo: KeyCombo? {
            let service = AppEnvironment.current.hotKeyService
            switch self {
            case .main:         return service.mainKeyCombo
            case .history:      return service.historyKeyCombo
            case .snippet:      return service.snippetKeyCombo
            case .secure:       return service.secureKeyCombo
            case .clearHistory: return service.clearHistoryKeyCombo
            }
        }

        func change(to keyCombo: KeyCombo?) {
            let service = AppEnvironment.current.hotKeyService
            switch self {
            case .main:         service.change(with: .main, keyCombo: keyCombo)
            case .history:      service.change(with: .history, keyCombo: keyCombo)
            case .snippet:      service.change(with: .snippet, keyCombo: keyCombo)
            case .secure:       service.change(with: .secure, keyCombo: keyCombo)
            case .clearHistory: service.changeClearHistoryKeyCombo(keyCombo)
            }
        }
    }

    // MARK: - Layout

    override func buildContent() {
        addSection(L10n.prefGlobalKeys, rows: GlobalKey.allCases.map { key in
            let recordView = ShortcutRecordView()
            recordView.keyCombo = key.keyCombo
            recordView.didChange = { key.change(to: $0) }
            return PreferenceRowView(title: key.title, controls: [recordView])
        })
        let windowKeys = [(L10n.prefMenu, L10n.prefKeysMenu), (L10n.secureInfo, L10n.prefKeysSecure),
                          (L10n.snippet, L10n.prefKeysSnippet), (L10n.encryptDecrypt, L10n.prefKeysCrypto),
                          (L10n.generateNewPassword, L10n.prefKeysPassword)]
        addSection(L10n.prefWindowKeys, rows: windowKeys.map { title, keys in
            PreferenceRowView(title: title, note: keys, controls: [])
        })
        addNote(L10n.prefKeysHint)
    }
}

/// 環境設定とスニペットの画面で使う、キーの割り当て欄。
/// 色は描くたびに決まるので、ライトとダークの切り替えにも追従する
final class ShortcutRecordView: RecordView {

    static let size = NSSize(width: 150, height: 26)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setUp()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setUp() {
        backgroundColor = .textBackgroundColor
        borderColor = .separatorColor
        borderWidth = 1
        cornerRadius = 6
        tintColor = .controlAccentColor
        clearButtonMode = .whenRecorded
        widthAnchor.constraint(equalToConstant: Self.size.width).isActive = true
        heightAnchor.constraint(equalToConstant: Self.size.height).isActive = true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}
