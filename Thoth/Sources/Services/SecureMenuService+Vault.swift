//
//  SecureMenuService+Vault.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//
//  強化した保護（SecureVault）の読み書きと、オン・オフの切り替え
//

import Foundation
import Security

/// 選択パネルに渡す、値を 1 つずつ開く手段。
/// 持っている間は鍵も残るので、パネルを開いたまま認証の猶予が過ぎても貼り付けられる
struct SecureValueOpener {
    let session: SecureVaultSession?

    /// 開けなかったら nil。暗号文をそのまま貼り付けたり表示したりしないため、呼び出し側は必ず分けて扱う
    func value(of field: SecureMenuItem.Field) -> String? {
        guard let session = session else { return field.value }
        return try? session.openValue(of: field)
    }
}

extension SecureMenuService {

    enum VaultChangeError: Error, Equatable {
        /// 今のセキュア情報を読めない
        case unreadable
        /// 書いた内容を読み直したら、元と一致しなかった。元の状態に戻してある
        case verificationFailed
        /// 元の状態に戻すこともできなかった
        case rollbackFailed
    }

    /// 切り替えの前に、新しい形式を試しに書く場所
    static let stagedVaultKey = "user-data-staged"

    // MARK: - State

    /// この Mac で強化した保護を使えるか
    var canUseVault: Bool { macKeys.isAvailable }

    /// 強化した保護がオンか（読み取れない新しい形式でも true）
    var isVaultEnabled: Bool {
        let (status, raw) = readEntry(account: Self.userDataKey)
        return status == errSecSuccess && raw.map(SecureVault.isVault) == true
    }

    /// 強化した保護をかけたエントリのラベル（「キーチェーンアクセス」に出る名前）
    static let vaultLabel = "Thoth Secure User Data (Secure Enclave)"

    /// 設定の表示のために、オンかどうかをラベルだけで見る。
    /// 中身を読まないので、認証していなくても秘密に触れず、キーチェーンの確認も出ない。
    /// **読み書きの判断には使わないこと**（実際の形式は `isVaultEnabled` で見る）
    var isVaultMarked: Bool {
        return [false, true].contains { dataProtection in
            var query = keychainQuery(account: Self.userDataKey, dataProtection: dataProtection)
            query[kSecMatchLimit as String] = kSecMatchLimitOne
            query[kSecReturnAttributes as String] = true
            var result: AnyObject?
            guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return false }
            return (result as? [String: Any])?[kSecAttrLabel as String] as? String == Self.vaultLabel
        }
    }

    /// ラベルを実際の形式に合わせる。中身には触れない
    func refreshVaultMark() {
        guard let raw = readEntry(account: Self.userDataKey).data else { return }
        let attributes = [kSecAttrLabel as String: Self.userDataLabel(for: raw)]
        for dataProtection in [false, true] {
            let query = keychainQuery(account: Self.userDataKey, dataProtection: dataProtection)
            if SecItemUpdate(query as CFDictionary, attributes as CFDictionary) == errSecSuccess { return }
        }
    }

    static func userDataLabel(for data: Data) -> String {
        return SecureVault.isVault(data) ? vaultLabel : "Thoth Secure User Data"
    }

    func currentVault() -> SecureVault? {
        guard let raw = readEntry(account: Self.userDataKey).data, SecureVault.isVault(raw) else { return nil }
        return try? SecureVault(serialized: raw)
    }

    // MARK: - Session

    /// 開いた鍵を返す。持っている間は、認証の猶予が過ぎても読み書きできる。
    /// 平文を表示する画面を開いている間だけ持ち、閉じたら必ず手放すこと
    func holdVaultSession() -> SecureVaultSession? {
        guard let session = sharedVaultSession, currentVault()?.contents.vaultID == session.vaultID else { return nil }
        return session
    }

    private func adopt(_ session: SecureVaultSession) {
        sharedVaultSession = session
        graceVaultSession = session
        scheduleSessionRelease()
    }

    /// 猶予期間が過ぎたら鍵を手放す。次に使うときまで放っておくと、常駐している間ずっとメモリに残る
    private func scheduleSessionRelease() {
        let elapsed = lastAuthenticatedDate.map { Date().timeIntervalSince($0) } ?? Self.authenticationGracePeriod
        let remaining = max(0, Self.authenticationGracePeriod - elapsed)
        DispatchQueue.main.asyncAfter(deadline: .now() + remaining) { [weak self] in
            guard let self = self, self.graceVaultSession != nil else { return }
            if self.isWithinAuthenticationGrace {
                self.scheduleSessionRelease()
            } else {
                self.graceVaultSession = nil
            }
        }
    }

    /// 開いた鍵があればそれを使い、無ければ、認証の猶予期間に限って Mac の鍵で開く
    private func session(for vault: SecureVault) throws -> SecureVaultSession {
        if let session = sharedVaultSession, session.vaultID == vault.contents.vaultID { return session }
        guard isWithinAuthenticationGrace else { throw SecureVault.VaultError.authenticationRequired }
        let dataKey = try macKeys.unwrap(vault.contents.macKey, vaultID: vault.contents.vaultID,
                                         context: currentAuthenticationContext())
        let session = SecureVaultSession(vaultID: vault.contents.vaultID, dataKey: dataKey)
        adopt(session)
        return session
    }

    // MARK: - Load / Write

    func loadVault(_ raw: Data, opensValues: Bool) -> (status: OSStatus, userData: SecureUserData?) {
        do {
            let vault = try SecureVault(serialized: raw)
            let session = try session(for: vault)
            return (errSecSuccess, try opensValues ? session.openAll(vault) : session.openBody(vault))
        } catch SecureVault.VaultError.macKeyUnavailable {
            needsRecoveryKey = true
            NSLog("[SecureMenuService] loadVault: the key of this Mac is not usable, recovery key is needed")
            return (errSecDecode, nil)
        } catch SecureVault.VaultError.authenticationRequired {
            return (errSecAuthFailed, nil)
        } catch {
            NSLog("[SecureMenuService] loadVault: failed to open, treating as unreadable")
            return (errSecDecode, nil)
        }
    }

    /// 強化した保護の形式のまま、中身だけを書き換える
    func writeVault(_ userData: SecureUserData, replacing current: Data) -> Bool {
        guard var vault = try? SecureVault(serialized: current), let session = try? session(for: vault) else {
            NSLog("[SecureMenuService] writeVault: rejected because the vault is not open")
            return false
        }
        do {
            vault.contents.body = try session.sealBody(userData)
            vault.contents.hasCryptoPassword = userData.hasCryptoPassword
            guard Self.isSame(try session.openAll(vault), userData) else { throw VaultChangeError.verificationFailed }
            try replaceUserDataEntry(with: try vault.serialized(), previous: current)
            return true
        } catch {
            NSLog("[SecureMenuService] writeVault: failed (\(error))")
            return false
        }
    }

    /// user-data を書き換え、読み直して確かめる。一致しなければ元の内容へ戻す
    private func replaceUserDataEntry(with data: Data, previous: Data?) throws {
        if writeUserDataEntry(data), readEntry(account: Self.userDataKey).data == data { return }
        if readEntry(account: Self.userDataKey).data == previous { throw VaultChangeError.verificationFailed }
        let restored = previous.map { writeUserDataEntry($0) } ?? removeEntry(account: Self.userDataKey)
        throw restored && readEntry(account: Self.userDataKey).data == previous
            ? VaultChangeError.verificationFailed : VaultChangeError.rollbackFailed
    }

    /// 中身が同じか（並びを固定した JSON で比べる）
    private static func isSame(_ lhs: SecureUserData, _ rhs: SecureUserData) -> Bool {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let left = try? encoder.encode(lhs), let right = try? encoder.encode(rhs) else { return false }
        return left == right
    }

    // MARK: - Turn On / Off

    /// 強化した保護をオンにする。すでにオンなら、鍵をすべて作り直す（回復キーの作り直し）。
    ///
    /// 直前に認証を通しておくこと。新しい形式を別の場所に書いて読み直し、**Mac の鍵と回復キーの
    /// 両方で開けて、中身が元と同じ**だと確かめてから置き換える
    ///
    /// - Returns: 平文で残っていた旧形式のエントリをすべて消せたか
    @discardableResult
    func enableVault(recoveryKey: RecoveryKey) throws -> Bool {
        let (status, loaded) = loadUserData()
        guard status == errSecSuccess || status == errSecItemNotFound else { throw VaultChangeError.unreadable }
        guard isWithinAuthenticationGrace else { throw SecureVault.VaultError.authenticationRequired }
        let userData = loaded ?? SecureUserData()
        // 失敗したときに戻す控え。読めなかったのを「無い」とみなすと、巻き戻しでエントリごと消してしまう
        let (previousStatus, previous) = readEntry(account: Self.userDataKey)
        guard previousStatus == errSecItemNotFound || (previousStatus == errSecSuccess && previous != nil) else {
            throw VaultChangeError.unreadable
        }

        let created = try SecureVault.create(userData, recoveryKey: recoveryKey, macKeys: macKeys)
        let data = try created.vault.serialized()
        var keepsStaged = false
        defer { if !keepsStaged { _ = removeEntry(account: Self.stagedVaultKey) } }
        guard writeEntry(account: Self.stagedVaultKey, label: "Thoth Secure User Data (staged)", data: data),
              let staged = readEntry(account: Self.stagedVaultKey).data else { throw VaultChangeError.verificationFailed }
        let vault = try SecureVault(serialized: staged)
        let dataKey = try macKeys.unwrap(vault.contents.macKey, vaultID: vault.contents.vaultID,
                                         context: currentAuthenticationContext())
        let macSession = SecureVaultSession(vaultID: vault.contents.vaultID, dataKey: dataKey)
        for session in [macSession, try vault.open(with: recoveryKey)] {
            guard Self.isSame(try session.openAll(vault), userData) else { throw VaultChangeError.verificationFailed }
        }

        do {
            try replaceUserDataEntry(with: data, previous: previous)
        } catch VaultChangeError.rollbackFailed {
            // 元の内容を失ったおそれがある。確かめ済みの試し書きは、回復キーで開ける控えとして残す
            keepsStaged = true
            throw VaultChangeError.rollbackFailed
        }
        adopt(created.session)
        needsRecoveryKey = false
        postItemsDidChange()
        return removePlaintextLeftovers()
    }

    /// 強化した保護をオフにし、旧版でも読める元の形式に戻す
    func disableVault() throws {
        guard let current = readEntry(account: Self.userDataKey).data, SecureVault.isVault(current) else { return }
        let (status, loaded) = loadUserData()
        guard status == errSecSuccess, let userData = loaded else { throw VaultChangeError.unreadable }
        let data = try JSONEncoder().encode(userData)
        guard Self.isSame(try JSONDecoder().decode(SecureUserData.self, from: data), userData) else {
            throw VaultChangeError.verificationFailed
        }
        try replaceUserDataEntry(with: data, previous: current)
        graceVaultSession = nil
        postItemsDidChange()
    }

    /// 平文で残っている旧形式のエントリを消す。残すと、強化した保護をかけた意味が無くなる
    private func removePlaintextLeftovers() -> Bool {
        var removed = [Self.legacyItemsKey, Self.legacyCryptoPasswordKey].allSatisfy { removeEntry(account: $0) }
        // Clipy 時代のエントリは、本来の保存先を使うときだけ消す（テストが実際のデータに触れないように）
        guard keychainService == Self.defaultKeychainService else { return removed }
        for account in [Self.userDataKey, Self.legacyItemsKey, Self.legacyCryptoPasswordKey] {
            let status = SecItemDelete(keychainQuery(account: account, service: Self.legacyKeychainService) as CFDictionary)
            removed = removed && (status == errSecSuccess || status == errSecItemNotFound)
        }
        return removed
    }

    // MARK: - Recovery

    /// 控えてある回復キーが今のものと合うか。合っていても何も変えない
    func isCurrentRecoveryKey(_ key: RecoveryKey) -> Bool {
        return (try? currentVault()?.open(with: key)) != nil
    }

    /// 回復キーで開き、この Mac の鍵で開けるようにする。回復キーは今後も同じものを使える。
    /// 直前に認証を通しておくこと
    ///
    /// - Returns: 保護を続けられるか。Secure Enclave の無い Mac では、開けないまま残さないよう元の形式に戻して false を返す
    @discardableResult
    func recoverVault(with key: RecoveryKey) throws -> Bool {
        guard let current = readEntry(account: Self.userDataKey).data else { throw VaultChangeError.unreadable }
        guard isWithinAuthenticationGrace else { throw SecureVault.VaultError.authenticationRequired }
        var vault = try SecureVault(serialized: current)
        let session = try vault.open(with: key)
        let userData = try session.openAll(vault)
        if macKeys.isAvailable {
            vault.contents.macKey = try session.wrapDataKey(using: macKeys)
            let dataKey = try macKeys.unwrap(vault.contents.macKey, vaultID: vault.contents.vaultID,
                                             context: currentAuthenticationContext())
            let macSession = SecureVaultSession(vaultID: vault.contents.vaultID, dataKey: dataKey)
            guard Self.isSame(try macSession.openAll(vault), userData) else { throw VaultChangeError.verificationFailed }
            try replaceUserDataEntry(with: try vault.serialized(), previous: current)
            adopt(session)
        } else {
            try replaceUserDataEntry(with: try JSONEncoder().encode(userData), previous: current)
        }
        needsRecoveryKey = false
        postItemsDidChange()
        return macKeys.isAvailable
    }
}
