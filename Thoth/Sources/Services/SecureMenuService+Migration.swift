//
//  SecureMenuService+Migration.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2018 Clipy Project.
//
//  旧形式・旧サービス名（Clipy）のエントリからの移行。SecureMenuService.swift の loadUserData から呼ぶ
//

import Foundation
import Security

extension SecureMenuService {

    /// 旧形式（all-items / crypto-password の 2 エントリ）から user-data へ移行する。
    /// 新エントリの読み戻し検証に成功した場合のみ旧エントリを削除する
    /// （検証前に消すと、書き込み失敗時にデータを失うため）
    func migrateLegacyUserData() -> (status: OSStatus, userData: SecureUserData?) {
        let (itemsStatus, itemsData) = readEntry(account: Self.legacyItemsKey)
        // 結果コードはログに出るので、変数名に password を含めない（CodeQL が機密情報のログ出力とみなすため）
        let (keyEntryStatus, passwordData) = readEntry(account: Self.legacyCryptoPasswordKey)
        // どちらかがアクセス拒否なら移行しない（読めないデータを上書き・削除しないため）
        if itemsStatus != errSecSuccess && itemsStatus != errSecItemNotFound { return (itemsStatus, nil) }
        if keyEntryStatus != errSecSuccess && keyEntryStatus != errSecItemNotFound { return (keyEntryStatus, nil) }
        // 旧エントリも無い場合は、Clipy 時代の旧サービス名からの移行を試みる
        if itemsStatus == errSecItemNotFound && keyEntryStatus == errSecItemNotFound {
            return migrateFromLegacyService()
        }

        var userData = SecureUserData()
        if let itemsData = itemsData {
            // 旧エントリを解釈できない場合は移行を中止する。空の items で user-data を
            // 作ってしまうと、読み戻し検証（空データでも成功する）を通過して
            // 旧エントリが削除され、アイテムが完全に失われる
            guard let decodedItems = try? JSONDecoder().decode([SecureMenuItem].self, from: itemsData) else {
                NSLog("[SecureMenuService] migrateLegacyUserData: failed to decode legacy all-items, migration aborted")
                return (errSecDecode, nil)
            }
            userData.items = decodedItems
        }
        if let passwordData = passwordData {
            userData.cryptoPassword = String(data: passwordData, encoding: .utf8)
        }

        // 新エントリへ書き込み → 読み戻し検証 → 成功時のみ旧エントリを削除。
        // 書き込みに失敗しても、読めた内容はそのまま返す（旧エントリは残っており次回再試行される）
        if writeUserData(userData) {
            let (verifyStatus, verifyRaw) = readEntry(account: Self.userDataKey)
            if verifyStatus == errSecSuccess, let verifyRaw = verifyRaw,
               (try? JSONDecoder().decode(SecureUserData.self, from: verifyRaw)) != nil {
                _ = removeEntry(account: Self.legacyItemsKey)
                _ = removeEntry(account: Self.legacyCryptoPasswordKey)
                NSLog("[SecureMenuService] migrated legacy keychain entries to user-data")
            }
        }
        return (errSecSuccess, userData)
    }

    /// Clipy 時代の旧サービス名のエントリから移行する（Thoth への改名対応）。
    /// user-data → 旧 2 エントリの順に探し、見つかれば新サービス名へ書き込む。
    /// 旧サービスのエントリはロールバックに備えてバックアップとして残す
    private func migrateFromLegacyService() -> (status: OSStatus, userData: SecureUserData?) {
        // テスト用などカスタムサービス名のインスタンスでは移行しない
        // （実環境の Clipy データがテスト用サービスへ流れ込むのを防ぐ）
        guard keychainService == Self.defaultKeychainService else { return (errSecItemNotFound, nil) }
        let (status, raw) = readEntry(account: Self.userDataKey, service: Self.legacyKeychainService)
        if status == errSecSuccess {
            // 旧サービスのエントリが読めたのに解釈できない場合は移行を中止する。
            // ここで素通りさせると旧 2 エントリ経由の探索に落ちて「新規インストール」
            // と誤判定され、移行できていないデータの上に空の状態が作られる
            guard let raw = raw,
                  let decoded = try? JSONDecoder().decode(SecureUserData.self, from: raw) else {
                NSLog("[SecureMenuService] migrateFromLegacyService: failed to decode legacy user-data, migration aborted")
                return (errSecDecode, nil)
            }
            if writeUserData(decoded) {
                NSLog("[SecureMenuService] migrated user-data from legacy Clipy service")
            }
            return (errSecSuccess, decoded)
        }
        // アクセス拒否は移行せずそのまま返す（読めないデータの上書き防止）
        if status != errSecItemNotFound { return (status, nil) }

        let (itemsStatus, itemsData) = readEntry(account: Self.legacyItemsKey, service: Self.legacyKeychainService)
        // 結果コードはログに出るので、変数名に password を含めない（CodeQL が機密情報のログ出力とみなすため）
        let (keyEntryStatus, passwordData) = readEntry(account: Self.legacyCryptoPasswordKey, service: Self.legacyKeychainService)
        if itemsStatus != errSecSuccess && itemsStatus != errSecItemNotFound { return (itemsStatus, nil) }
        if keyEntryStatus != errSecSuccess && keyEntryStatus != errSecItemNotFound { return (keyEntryStatus, nil) }
        // 旧サービスにも無い = 新規インストール
        if itemsStatus == errSecItemNotFound && keyEntryStatus == errSecItemNotFound {
            return (errSecItemNotFound, nil)
        }

        var userData = SecureUserData()
        if let itemsData = itemsData {
            // 解釈できない旧データを空で置き換えないよう、移行を中止する（上記と同じ理由）
            guard let decodedItems = try? JSONDecoder().decode([SecureMenuItem].self, from: itemsData) else {
                NSLog("[SecureMenuService] migrateFromLegacyService: failed to decode legacy all-items, migration aborted")
                return (errSecDecode, nil)
            }
            userData.items = decodedItems
        }
        if let passwordData = passwordData {
            userData.cryptoPassword = String(data: passwordData, encoding: .utf8)
        }
        if writeUserData(userData) {
            NSLog("[SecureMenuService] migrated legacy entries from legacy Clipy service")
        }
        return (errSecSuccess, userData)
    }
}
