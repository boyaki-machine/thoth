//
//  CPYHistoryPreferenceViewController.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// 同じ内容をもう一度コピーしたときの扱い。
///
/// 設定は 2 つの真偽値で保存する（旧バージョンと同じキーなので、戻しても設定が残る）。
/// 以前はチェックボックスを 2 つ並べていたが、組み合わせてどうなるのかが読み取れなかった
enum DuplicateCopyPolicy: Int, CaseIterable {
    case moveToTop
    case keepBoth
    case ignore

    init(copiesSameHistory: Bool, overwritesSameHistory: Bool) {
        // 上書きしない設定では毎回別の履歴として保存されるので、
        // 「記録しない」と組み合わせても両方残る（ClipService.save の動き）
        if !overwritesSameHistory {
            self = .keepBoth
        } else {
            self = copiesSameHistory ? .moveToTop : .ignore
        }
    }

    var copiesSameHistory: Bool { self != .ignore }
    var overwritesSameHistory: Bool { self != .keepBoth }

    static func load(from defaults: UserDefaults) -> DuplicateCopyPolicy {
        return DuplicateCopyPolicy(copiesSameHistory: defaults.bool(forKey: Constants.UserDefaults.copySameHistory),
                                   overwritesSameHistory: defaults.bool(forKey: Constants.UserDefaults.overwriteSameHistory))
    }

    func save(to defaults: UserDefaults) {
        defaults.set(copiesSameHistory, forKey: Constants.UserDefaults.copySameHistory)
        defaults.set(overwritesSameHistory, forKey: Constants.UserDefaults.overwriteSameHistory)
    }

    var title: String {
        switch self {
        case .moveToTop: return L10n.prefDuplicateMoveToTop
        case .keepBoth:  return L10n.prefDuplicateKeepBoth
        case .ignore:    return L10n.prefDuplicateIgnore
        }
    }
}

/// 環境設定「履歴」。何を何件残すか
final class CPYHistoryPreferenceViewController: PreferencePaneViewController {

    override func buildContent() {
        let orders = [PreferencePopUp.Item(title: L10n.prefOrderLastUsed, value: 1),
                      PreferencePopUp.Item(title: L10n.prefOrderCreated, value: 0)]
        let policies = DuplicateCopyPolicy.allCases.map { PreferencePopUp.Item(title: $0.title, value: $0.rawValue) }
        addSection(L10n.prefStorage, rows: [
            // 0 は受け付けない。掃除が「上限なし」とみなすので、残さないつもりの人の履歴が増え続ける
            PreferenceRowView(title: L10n.prefHistorySize,
                              controls: [makeNumberField(Constants.UserDefaults.maxHistorySize, minimum: 1), makeUnit(L10n.prefUnitItems)]),
            PreferenceRowView(title: L10n.prefHistoryOrder, controls: [
                makePopUp(items: orders,
                          read: { [weak self] in self?.defaults.bool(forKey: Constants.UserDefaults.reorderClipsAfterPasting) == true ? 1 : 0 },
                          write: { [weak self] in self?.defaults.set($0 == 1, forKey: Constants.UserDefaults.reorderClipsAfterPasting) })
            ]),
            PreferenceRowView(title: L10n.prefDuplicate, controls: [
                makePopUp(items: policies,
                          read: { [weak self] in self.map { DuplicateCopyPolicy.load(from: $0.defaults).rawValue } ?? 0 },
                          write: { [weak self] in
                              guard let self = self else { return }
                              DuplicateCopyPolicy(rawValue: $0)?.save(to: self.defaults)
                          })
            ])
        ])
        addSection(L10n.prefStoreTypes, rows: Self.storeTypes.map { type, title in
            PreferenceRowView(title: title, controls: [
                makeSwitch(read: { [weak self] in self?.isStored(type) ?? false },
                           write: { [weak self] in self?.setStored($0, type: type) })
            ])
        })
    }

    // MARK: - Store Types

    /// 保存する種類（設定のキーと項目名）。キーは `CPYClipData.availableTypesString` と同じもの
    static var storeTypes: [(String, String)] {
        return [("String", L10n.prefTypeText), ("RTF", L10n.prefTypeRTF), ("RTFD", L10n.prefTypeRTFD), ("PDF", "PDF"),
                ("Filenames", L10n.prefTypeFilenames), ("URL", "URL"), ("TIFF", L10n.prefTypeImage)]
    }

    private var storedTypes: [String: Any] {
        return defaults.dictionary(forKey: Constants.UserDefaults.storeTypes) ?? [:]
    }

    private func isStored(_ type: String) -> Bool {
        return (storedTypes[type] as? NSNumber)?.boolValue ?? false
    }

    private func setStored(_ isStored: Bool, type: String) {
        var types = storedTypes
        types[type] = NSNumber(value: isStored)
        defaults.set(types, forKey: Constants.UserDefaults.storeTypes)
    }
}
