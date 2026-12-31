//
//  CryptoForm.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// 暗号化・復号のどちらを行うか
enum CryptoMode: Int, CaseIterable {
    case encrypt
    case decrypt

    var title: String { self == .encrypt ? L10n.cryptoEncrypt : L10n.cryptoDecrypt }
    var key: String { self == .encrypt ? "⌘E" : "⌘D" }
}

/// 暗号化画面の入力の規則（純粋関数だけを置く。ウィンドウ無しで確かめられる）
enum CryptoForm {

    /// 復号する名前が決められないときに付ける接頭辞。元のファイルと同じ名前になるのを避ける
    static let decryptedPrefix = "decrypted-"

    static func isEncryptedFile(_ url: URL, isFolder: Bool) -> Bool {
        return !isFolder && url.pathExtension.lowercased() == CryptoService.encryptedExtension
    }

    /// 選んだものから、行う処理を決める。
    /// 拡張子を変えた暗号化ファイルも復号できるよう、利用者が自分で「復号」を選んでいれば、ふつうのファイルでは変えない
    static func mode(for url: URL, isFolder: Bool, current: CryptoMode, isChosenByUser: Bool) -> CryptoMode {
        if isEncryptedFile(url, isFolder: isFolder) { return .decrypt }
        if isFolder { return .encrypt }
        return isChosenByUser ? current : .encrypt
    }

    /// 保存名の初期値
    static func defaultOutputName(for url: URL, mode: CryptoMode) -> String {
        switch mode {
        case .encrypt:
            return "\(url.lastPathComponent).\(CryptoService.encryptedExtension)"
        case .decrypt:
            guard isEncryptedFile(url, isFolder: false) else { return decryptedPrefix + url.lastPathComponent }
            return url.deletingPathExtension().lastPathComponent
        }
    }

    /// 処理を切り替えたあとの保存名。自分で書き換えた名前は残す
    static func outputName(current: String, for url: URL, from old: CryptoMode, to new: CryptoMode) -> String {
        guard current.isEmpty || current == defaultOutputName(for: url, mode: old) else { return current }
        return defaultOutputName(for: url, mode: new)
    }
}

/// 暗号化画面のキー操作の判定（純粋関数）
enum CryptoKeyAction: Equatable {
    case chooseFile
    case touchID
    /// もう一方の処理へ切り替える
    case switchMode(CryptoMode)
    case run

    /// - Parameter isFinished: 完了の画面を出しているか
    static func action(character: String?, modifiers: NSEvent.ModifierFlags,
                       mode: CryptoMode, isFinished: Bool) -> CryptoKeyAction? {
        guard modifiers.intersection([.command, .shift, .option, .control]) == .command else { return nil }
        switch character {
        case "f": return .chooseFile
        case "t": return isFinished ? nil : .touchID
        case "e": return mode == .encrypt && !isFinished ? .run : .switchMode(.encrypt)
        case "d": return mode == .decrypt && !isFinished ? .run : .switchMode(.decrypt)
        default:  return nil
        }
    }
}
