//
//  SecureItemsTransfer.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Foundation

/// セキュア情報のファイル入出力。UI を持たないので、
/// 呼び出し元の画面に依存せず同じ処理を使える。
///
/// 入出力の単位は「ユーザー自身が設定した機微情報」（`SecureUserData`）。
/// セキュアアイテムに加えて指紋パスワードも含まれる。アプリが自動生成する
/// 環境固有の情報（DB 暗号鍵等）は対象外。
///
/// **書き出すファイルは、必ずパスワードで暗号化する。** 形式は「ファイルの暗号化」と同じで、
/// Thoth が無くても `openssl` だけで JSON に戻せる（`CryptoService` を参照）。
/// 取り込みは、v1.6.6 以前に書き出した平文の JSON も読める。
enum SecureItemsTransfer {

    /// 保存ダイアログに出す既定のファイル名
    static let defaultFileName = "thoth-secure-items.json.enc"

    /// 書き出しのパスワードに求める最短の文字数。
    /// ファイルを盗まれると総当たりを止める手段が無いので、短いものは受け付けない
    static let minimumPasswordLength = 12

    /// 書き出しのパスワードを使えない理由
    enum PasswordProblem: Equatable {
        case tooShort
        case mismatch
    }

    enum TransferError: LocalizedError {
        /// キーチェーンを読み出せなかった（0 件として書き出してはいけない状態）
        case keychainUnreadable

        var errorDescription: String? {
            switch self {
            case .keychainUnreadable: return L10n.secureItemsKeychainAccessDenied
            }
        }
    }

    /// 書き出す内容を組み立てる。
    ///
    /// **読み出せたかどうかを必ずここで確かめる。** 呼び出し側の入口判定は
    /// 直近の読み込み結果を写した控えを見ているだけなので、保存パネルを開いている間に
    /// 読めなくなると 0 件のまま素通りし、ユーザーのバックアップを空で上書きしてしまう
    static func exportData(using service: SecureMenuService) throws -> Data {
        // アイテムと指紋パスワードは 1 回で読む。分けて読むと、2 回目だけ読めなかったときに
        // 指紋パスワードの無いバックアップが、成功として出来上がる
        let (status, userData) = service.loadUserData()
        guard status == errSecSuccess || status == errSecItemNotFound else { throw TransferError.keychainUnreadable }
        return try encode(items: (userData?.items ?? []).sorted { $0.displayOrder < $1.displayOrder },
                          cryptoPassword: userData?.cryptoPassword)
    }

    /// 書き出しのパスワードを確かめる（純粋関数）。使えるなら nil
    static func passwordProblem(_ password: String, confirmation: String) -> PasswordProblem? {
        guard password.count >= minimumPasswordLength else { return .tooShort }
        return password == confirmation ? nil : .mismatch
    }

    /// 書き出す内容を暗号化し、**同じパスワードで元に戻せることを確かめてから**返す。
    /// 開けないバックアップは、必要になったときに初めて気づくことになるため。
    /// 鍵の導出に時間がかかるので、メインスレッドから直接呼ばないこと
    static func seal(_ data: Data, password: String) throws -> Data {
        let service = CryptoService()
        let sealed = try service.sealData(data, password: password)
        guard try service.openData(sealed, password: password) == data else {
            throw CryptoService.CryptoError.encryptFailed
        }
        return sealed
    }

    /// 取り込むファイルを開くのにパスワードが要るか（平文の JSON なら false）
    static func requiresPassword(_ data: Data) -> Bool {
        return CryptoService.isContainer(data)
    }

    /// 暗号化して書き出したファイルを復号する。メインスレッドから直接呼ばないこと
    static func open(_ data: Data, password: String) throws -> Data {
        return try CryptoService().openData(data, password: password)
    }

    /// 書き出したファイルを本人だけが読み書きできる権限（0600）で保存する。
    ///
    /// 中身は暗号化されているが、パスワードの総当たりを試す材料になるので、既定の 0644 で作らない。
    /// 共有フォルダや外部ディスクに置いたときに他のユーザーから読めるため。権限を付けた空のファイルに書いてから
    /// 差し替えるので、内容が 0644 のまま見える瞬間も作らない。既にあるファイルを上書きする
    /// ときも、元のファイルの権限は引き継がない
    static func writeOwnerOnly(_ data: Data, to url: URL) throws {
        let fileManager = FileManager.default
        let temporary = url.deletingLastPathComponent()
            .appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString).tmp")
        guard fileManager.createFile(atPath: temporary.path, contents: nil,
                                     attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSURLErrorKey: url])
        }
        do {
            let handle = try FileHandle(forWritingTo: temporary)
            defer { try? handle.close() }
            try handle.write(contentsOf: data)
            try handle.synchronize()
            if fileManager.fileExists(atPath: url.path) {
                _ = try fileManager.replaceItemAt(url, withItemAt: temporary, options: .usingNewMetadataOnly)
            } else {
                try fileManager.moveItem(at: temporary, to: url)
            }
            try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            try? fileManager.removeItem(at: temporary)
            throw error
        }
    }

    /// 書き出す JSON を作る。
    /// 差分を見やすくするため整形して並びも固定する（バックアップの比較に使える）
    static func encode(items: [SecureMenuItem], cryptoPassword: String?) throws -> Data {
        let userData = SecureUserData(items: items, cryptoPassword: cryptoPassword)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(userData)
    }

    /// 取り込みファイルを解釈する（純粋関数）。
    /// 現行形式（`SecureUserData` オブジェクト）を優先し、
    /// 旧形式（アイテムの配列のみ）もフォールバックで読み込める
    static func parseImport(_ data: Data) throws -> (items: [SecureMenuItem], cryptoPassword: String?) {
        if let userData = try? JSONDecoder().decode(SecureUserData.self, from: data) {
            let password = (userData.cryptoPassword?.isEmpty ?? true) ? nil : userData.cryptoPassword
            return (userData.items, password)
        }
        return (try JSONDecoder().decode([SecureMenuItem].self, from: data), nil)
    }

    /// 指紋パスワードの上書き確認が要るかを判定する（純粋関数）。
    ///
    /// 上書きすると、以前そのパスワードで暗号化したファイルを開けなくなることがある。
    /// **登録済みで、かつ内容が異なる場合だけ**確認する（同じ内容や未登録なら黙って進めてよい）
    static func replacesCryptoPassword(current: String?, incoming: String?) -> Bool {
        guard let incoming = incoming, !incoming.isEmpty else { return false }
        guard let current = current, !current.isEmpty else { return false }
        return current != incoming
    }

    /// 取り込みを反映する。
    ///
    /// アイテムは 1 回の書き込みでまとめて保存する
    /// （1 件ずつ保存すると件数分の Keychain 往復と変更通知が発生する）。
    /// 同じ `itemID` は上書き、それ以外は末尾に追加される。
    /// 上書きでも、ファイルに無いフィールドは残す（`restoring(_:over:)`）
    ///
    /// **取り消し（⌘Z）が戻すのはアイテムだけで、指紋パスワードは戻らない。**
    /// 置き換えは「開けなくなる」旨の確認を通したときにしか起きないため、
    /// 取り消しが部分的になることを承知で許容している
    @discardableResult
    static func apply(items: [SecureMenuItem], cryptoPassword: String?,
                      using service: SecureMenuService) -> Bool {
        var succeeded = true
        if let cryptoPassword = cryptoPassword, !cryptoPassword.isEmpty {
            // 失敗を握りつぶすと「N 件インポートしました」と出たまま
            // 指紋パスワードだけ入っていない状態に気づけない
            succeeded = service.saveCryptoPassword(cryptoPassword)
        }
        // 0 件のファイルを取り込んだときは「何もしなかった」を成功として返す
        guard !items.isEmpty else { return succeeded }
        let existing = Dictionary(service.loadAllItems().map { ($0.itemID, $0) }, uniquingKeysWith: { first, _ in first })
        return service.save(items.map { item in existing[item.itemID].map { restoring(item, over: $0) } ?? item }) && succeeded
    }

    /// 同じアイテムをファイルの内容に戻す（純粋関数）。
    ///
    /// ファイルに無いフィールドは末尾に残す。古いバックアップを取り込んだだけで、書き出した後に足した
    /// TOTP などが消えると、元に戻す手段が無い。変更履歴も両方のものを残す。
    /// `fieldID` の無い旧形式のファイルは読むたびに ID が変わるので、種別と Label が同じなら同じものとみなす。
    /// ただし、値が違っていて旧値を履歴に残せない種別（TOTP など）は、両方を残す
    static func restoring(_ item: SecureMenuItem, over existing: SecureMenuItem) -> SecureMenuItem {
        let importedIDs = Set(item.fields.map(\.fieldID))
        var remaining = existing.fields.filter { !importedIDs.contains($0.fieldID) }
        var restored = item
        restored.fields = item.fields.map { field in
            if let current = existing.fields.first(where: { $0.fieldID == field.fieldID }) {
                return field.mergingHistory(of: current)
            }
            guard let index = remaining.firstIndex(where: {
                $0.kind == field.kind && $0.label == field.label && ($0.value == field.value || field.kind.retainsValueHistory)
            }) else { return field }
            return field.mergingHistory(of: remaining.remove(at: index))
        }
        restored.fields += remaining
        return restored
    }

    /// 取り込んだアイテムが、すべて同じ値で保存されているか（純粋関数）
    static func contains(_ items: [SecureMenuItem], in saved: [SecureMenuItem]) -> Bool {
        let savedByID = Dictionary(saved.map { ($0.itemID, $0) }, uniquingKeysWith: { first, _ in first })
        return items.allSatisfy { item in
            savedByID[item.itemID]?.fields.map(\.value) == item.fields.map(\.value)
        }
    }
}
