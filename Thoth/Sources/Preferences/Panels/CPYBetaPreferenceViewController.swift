//
//  CPYBetaPreferenceViewController.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Econa77 on 2016/06/28.
//
//  Copyright © 2015-2018 Clipy Project.
//

import Cocoa

/// 環境設定「ベータ機能」
final class CPYBetaPreferenceViewController: PreferencePaneViewController {

    // MARK: - Joke Language

    /// ジョーク言語の選択肢。rawValue はポップアップの項目インデックスに対応する
    private enum JokeLanguage: Int, CaseIterable {
        case systemDefault = 0
        case latin
        case hieroglyphs

        /// AppleLanguages に書き込む言語コード（nil = システム標準 = 上書きなし）
        var code: String? {
            switch self {
            case .systemDefault: return nil
            case .latin: return "la"
            case .hieroglyphs: return "egy"
            }
        }

        var title: String {
            switch self {
            case .systemDefault: return L10n.betaLanguageSystemDefault
            case .latin: return L10n.betaLanguageLatin
            case .hieroglyphs: return L10n.betaLanguageHieroglyphs
            }
        }
    }

    /// テストから部品を探すための識別子
    enum ViewID {
        static let debugLogSwitch = NSUserInterfaceItemIdentifier("beta.debugLogSwitch")
        static let debugLogShowButton = NSUserInterfaceItemIdentifier("beta.debugLogShowButton")
    }

    // MARK: - Layout

    override func buildContent() {
        addNote(L10n.prefBetaNote)
        addSection(L10n.prefModifierActions, rows: [
            makeModifierRow(L10n.prefPastePlain, key: Constants.Beta.pastePlainText,
                            modifierKey: Constants.Beta.pastePlainTextModifier),
            makeModifierRow(L10n.prefDeleteHistory, key: Constants.Beta.deleteHistory,
                            modifierKey: Constants.Beta.deleteHistoryModifier),
            makeModifierRow(L10n.prefPasteAndDelete, key: Constants.Beta.pasteAndDeleteHistory,
                            modifierKey: Constants.Beta.pasteAndDeleteHistoryModifier)
        ])
        addSection(L10n.prefScreenshot, rows: [
            PreferenceRowView(title: L10n.prefSaveScreenshots, controls: [makeSwitch(Constants.Beta.observerScreenshot)])
        ])
        // これらの言語は macOS のシステム言語リストから選べないため、
        // アプリドメインの AppleLanguages を直接上書きして切り替える
        let languages = JokeLanguage.allCases.map { PreferencePopUp.Item(title: $0.title, value: $0.rawValue) }
        addSection(L10n.prefLanguage, rows: [
            PreferenceRowView(title: L10n.prefDisplayLanguage, note: L10n.betaLanguageRestartMessage, controls: [
                makePopUp(items: languages,
                          read: { [weak self] in self?.currentJokeLanguage().rawValue ?? 0 },
                          write: { [weak self] in self?.changeLanguage(to: JokeLanguage(rawValue: $0) ?? .systemDefault) })
            ])
        ])
        // 利用者が知らないうちに行動を記録しないよう、既定はオフで、何を保存して何を保存しないかを
        // その場に書く。「表示」で保存中の中身をいつでも確かめられる
        let showButton = NSButton(title: L10n.betaDebugLogShow, target: self, action: #selector(showDebugLog))
        showButton.identifier = ViewID.debugLogShowButton
        let debugSwitch = makeSwitch(Constants.Beta.saveDebugLog)
        debugSwitch.identifier = ViewID.debugLogSwitch
        addSection(L10n.prefInvestigation, rows: [
            PreferenceRowView(title: L10n.betaDebugLog, note: L10n.betaDebugLogNote, controls: [showButton, debugSwitch])
        ])
    }

    private func makeModifierRow(_ title: String, key: String, modifierKey: String) -> NSView {
        // 値は PasteService が見る番号（0: Command, 1: Shift, 2: Control, 3: Option）
        let modifiers = ["⌘ Command", "⇧ Shift", "⌃ Control", "⌥ Option"].enumerated().map {
            PreferencePopUp.Item(title: $0.element, value: $0.offset)
        }
        return PreferenceRowView(title: title, controls: [
            makePopUp(modifierKey, items: modifiers, enabledWhen: { [weak self] in self?.defaults.bool(forKey: key) ?? false }),
            makeSwitch(key)
        ])
    }

    // MARK: - Debug Log

    /// 保存中のデバッグ情報を Finder で示す（まだ無ければフォルダを開く）
    @objc private func showDebugLog() {
        let log = DebugLog.shared
        if FileManager.default.fileExists(atPath: log.fileURL.path) {
            NSWorkspace.shared.activateFileViewerSelecting([log.fileURL])
        } else {
            let alert = NSAlert()
            alert.messageText = L10n.betaDebugLogEmpty
            alert.addButton(withTitle: L10n.close)
            if let window = view.window { alert.beginSheetModal(for: window) }
        }
    }

    // MARK: - Language Switcher

    /// 現在アプリドメインに設定されているジョーク言語を返す。
    /// UserDefaults.standard.array(forKey:) はグローバルドメイン（システム言語）も
    /// 返してしまうため、アプリドメインの永続値だけを見る
    private func currentJokeLanguage() -> JokeLanguage {
        guard let bundleIdentifier = Bundle.main.bundleIdentifier,
              let domain = UserDefaults.standard.persistentDomain(forName: bundleIdentifier),
              let first = (domain["AppleLanguages"] as? [String])?.first else { return .systemDefault }
        switch first {
        case "la": return .latin
        case "egy": return .hieroglyphs
        default: return .systemDefault
        }
    }

    private func changeLanguage(to selected: JokeLanguage) {
        let defaults = UserDefaults.standard
        if let code = selected.code {
            // ジョーク言語に無いキーや OS 標準ダイアログのために、
            // システムの優先言語をフォールバックとして後ろに残す
            let fallback = Locale.preferredLanguages.filter { language in
                language != "la" && language != "egy"
                    && !language.hasPrefix("la-") && !language.hasPrefix("egy-")
            }
            defaults.set([code] + fallback, forKey: "AppleLanguages")
        } else {
            defaults.removeObject(forKey: "AppleLanguages")
        }
        promptRestart()
    }

    /// 言語は起動時に確定するため、再起動を促す
    private func promptRestart() {
        guard let window = view.window else { return }
        let alert = NSAlert()
        alert.messageText = L10n.betaLanguageRestartMessage
        alert.addButton(withTitle: L10n.betaLanguageRestartNow)
        alert.addButton(withTitle: L10n.close)
        alert.beginSheetModal(for: window) { response in
            guard response == .alertFirstButtonReturn else { return }
            UserDefaults.standard.synchronize()
            CodeSignService.relaunch()
        }
    }
}
