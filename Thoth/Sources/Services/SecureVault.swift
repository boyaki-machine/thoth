//
//  SecureVault.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import CryptoKit
import Foundation

/// 強化した保護をオンにしたときの、セキュア情報の保存形式。
///
/// セキュア情報を乱数のデータ鍵で暗号化し、データ鍵は「この Mac の鍵」（Secure Enclave）と
/// 「回復キー」のそれぞれで包んで、一緒に 1 つのキーチェーンエントリ（user-data）に置く。
/// 1 つにまとめるのは、更新の途中で止まっても、中身と鍵の組が食い違わないようにするため。
///
/// **先頭のマジックは、JSON として読めない並びにしてある。** 旧版（v1.6.6 以前）は読めない内容を
/// 「破損」とみなして書き込みを止める。JSON にすると、旧版は欠けたキーを補って 0 件と解釈し、
/// 次の保存で中身を消してしまう。
struct SecureVault {

    enum VaultError: Error, Equatable {
        /// 形式を読み取れない（破損、または新しい版の形式）
        case malformed
        /// 回復キーが違う
        case wrongRecoveryKey
        /// 本人確認が済んでいないので、この Mac の鍵を使えない
        case authenticationRequired
        /// この Mac の鍵で開けない（別の Mac で作った、鍵が失われたなど）。回復キーなら開ける
        case macKeyUnavailable
    }

    static let magic = Data("THVAULT".utf8) + Data([1])

    /// マジックに続けて JSON で保存する部分
    struct Contents: Codable, Equatable {
        /// 保護をオンにするたびに変わる番号。鍵の導出に混ぜ、別の回の中身や鍵と混ざらないようにする
        let vaultID: UUID
        /// 指紋パスワードが登録済みか。認証の前に知る必要があるので、暗号化しない（改ざんは検知する）
        var hasCryptoPassword: Bool
        var macKey: MacKeySlot
        let recovery: Data
        var body: Data
    }

    /// この Mac の鍵で包んだデータ鍵と、開くのに要るもの
    struct MacKeySlot: Codable, Equatable {
        /// Secure Enclave の鍵の控え。この Mac の Secure Enclave でしか使えない
        let p256Key: Data
        let p256Ephemeral: Data
        /// 耐量子の鍵（macOS 26 以降で作ったときだけ）
        let mlkemKey: Data?
        let mlkemCiphertext: Data?
        let wrappedKey: Data
    }

    var contents: Contents

    // MARK: - Serialization

    static func isVault(_ data: Data) -> Bool {
        // 版の番号が違っても「JSON ではない保存形式」と分かるように、番号の手前までで判別する
        return data.starts(with: magic.dropLast())
    }

    init(contents: Contents) {
        self.contents = contents
    }

    init(serialized data: Data) throws {
        guard data.starts(with: Self.magic),
              let contents = try? JSONDecoder().decode(Contents.self, from: data.dropFirst(Self.magic.count)) else {
            throw VaultError.malformed
        }
        self.contents = contents
    }

    func serialized() throws -> Data {
        return try Self.magic + JSONEncoder().encode(contents)
    }

    // MARK: - Create / Open

    /// 新しいデータ鍵を作って暗号化する
    static func create(_ userData: SecureUserData, recoveryKey: RecoveryKey,
                       macKeys: MacKeyProviding) throws -> (vault: SecureVault, session: SecureVaultSession) {
        let vaultID = UUID()
        let dataKey = SymmetricKey(size: .bits256)
        let session = SecureVaultSession(vaultID: vaultID, dataKey: dataKey)
        let hasCryptoPassword = userData.hasCryptoPassword
        let contents = try Contents(vaultID: vaultID, hasCryptoPassword: hasCryptoPassword,
                                    macKey: macKeys.wrap(dataKey, vaultID: vaultID),
                                    recovery: wrap(dataKey, with: recoveryKey, vaultID: vaultID),
                                    body: session.sealBody(userData))
        return (SecureVault(contents: contents), session)
    }

    /// 回復キーで開く
    func open(with recoveryKey: RecoveryKey) throws -> SecureVaultSession {
        let vaultID = contents.vaultID
        guard let raw = try? AES.GCM.open(AES.GCM.SealedBox(combined: contents.recovery),
                                          using: Self.recoveryWrappingKey(recoveryKey, vaultID: vaultID),
                                          authenticating: vaultID.data) else { throw VaultError.wrongRecoveryKey }
        return SecureVaultSession(vaultID: vaultID, dataKey: SymmetricKey(data: raw))
    }

    // MARK: - Recovery Key

    private static func recoveryWrappingKey(_ key: RecoveryKey, vaultID: UUID) -> SymmetricKey {
        // 回復キーは 160 ビットの乱数なので、総当たりを遅くする計算（PBKDF2 など）は要らない
        return HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: key.secret), salt: vaultID.data,
                                      info: Data("Thoth vault v1 recovery".utf8), outputByteCount: 32)
    }

    private static func wrap(_ dataKey: SymmetricKey, with key: RecoveryKey, vaultID: UUID) throws -> Data {
        let sealed = try AES.GCM.seal(dataKey.withUnsafeBytes { Data($0) },
                                      using: recoveryWrappingKey(key, vaultID: vaultID), authenticating: vaultID.data)
        return try sealed.combined.unwrapped()
    }
}

// MARK: - Session

/// 開いた状態の鍵。**持っている間だけ**中身を読み書きでき、手放すとメモリからも消える
/// （`SymmetricKey` は解放のときに内容を消す）。
///
/// 値は二重に暗号化する。マスクした値・TOTP の秘密・それらの履歴・指紋パスワードは、全体の暗号化を
/// 解いても暗号文のままで、使うときに 1 つずつ開く。平文がメモリに載る範囲を減らすため
final class SecureVaultSession {

    /// 暗号化した値の目印。もともとこの並びで始まる値は、マスクの有無に関わらず暗号化して見分ける
    static let sealedPrefix = "\u{1}thoth-sealed:1:"

    let vaultID: UUID
    private let dataKey: SymmetricKey
    private let bodyKey: SymmetricKey
    private let valueKey: SymmetricKey

    init(vaultID: UUID, dataKey: SymmetricKey) {
        self.vaultID = vaultID
        self.dataKey = dataKey
        func derive(_ purpose: String) -> SymmetricKey {
            return HKDF<SHA256>.deriveKey(inputKeyMaterial: dataKey, salt: vaultID.data,
                                          info: Data("Thoth vault v1 \(purpose)".utf8), outputByteCount: 32)
        }
        bodyKey = derive("body")
        valueKey = derive("value")
    }

    /// この Mac の鍵で包み直す（回復キーで開いた後、新しい Mac で使えるようにする）
    func wrapDataKey(using macKeys: MacKeyProviding) throws -> SecureVault.MacKeySlot {
        return try macKeys.wrap(dataKey, vaultID: vaultID)
    }

    // MARK: - Body

    func sealBody(_ userData: SecureUserData) throws -> Data {
        var sealed = userData
        sealed.items = try userData.items.map { try mapValues(of: $0, needsMapping: { needsSealing($0, in: $1) }, transform: seal) }
        if let password = userData.cryptoPassword { sealed.cryptoPassword = try seal(password, context: Self.cryptoPasswordContext) }
        sealed.attachmentPassword = try userData.attachmentPassword.map { try seal($0, context: Self.attachmentPasswordContext) }
        let box = try AES.GCM.seal(JSONEncoder().encode(sealed), using: bodyKey,
                                   authenticating: header(hasCryptoPassword: userData.hasCryptoPassword))
        return try box.combined.unwrapped()
    }

    /// 全体の暗号化だけを解く。マスクした値などは暗号文のまま残る（`openValue` で 1 つずつ開く）
    func openBody(_ vault: SecureVault) throws -> SecureUserData {
        guard vault.contents.vaultID == vaultID else { throw SecureVault.VaultError.malformed }
        let plain = try AES.GCM.open(AES.GCM.SealedBox(combined: vault.contents.body), using: bodyKey,
                                     authenticating: header(hasCryptoPassword: vault.contents.hasCryptoPassword))
        return try JSONDecoder().decode(SecureUserData.self, from: plain)
    }

    /// 値もすべて開く
    func openAll(_ vault: SecureVault) throws -> SecureUserData {
        var userData = try openBody(vault)
        userData.items = try userData.items.map { try mapValues(of: $0, needsMapping: { value, _ in Self.isSealed(value) }, transform: open) }
        userData.cryptoPassword = try userData.cryptoPassword.map { try open($0, context: Self.cryptoPasswordContext) }
        userData.attachmentPassword = try userData.attachmentPassword.map { try open($0, context: Self.attachmentPasswordContext) }
        return userData
    }

    /// 暗号化されていない部分も、書き換えられたら開けなくなるように結び付ける
    private func header(hasCryptoPassword: Bool) -> Data {
        return SecureVault.magic + vaultID.data + Data([hasCryptoPassword ? 1 : 0])
    }

    // MARK: - Values

    private static let cryptoPasswordContext = "crypto-password"
    private static let attachmentPasswordContext = "attachment-password"

    static func isSealed(_ value: String) -> Bool { value.hasPrefix(sealedPrefix) }

    /// フィールドの値を開く。暗号化されていなければそのまま返す
    func openValue(of field: SecureMenuItem.Field) throws -> String {
        return Self.isSealed(field.value) ? try open(field.value, context: field.fieldID) : field.value
    }

    /// 値で検索できないフィールド（マスクした値・TOTP の秘密）を暗号化する。
    /// 検索できるものは、開かずに絞り込む必要があるので、全体の暗号化だけにする
    private func needsSealing(_ value: String, in field: SecureMenuItem.Field) -> Bool {
        return !field.isValueSearchable || Self.isSealed(value)
    }

    private func mapValues(of item: SecureMenuItem, needsMapping: (String, SecureMenuItem.Field) -> Bool,
                           transform: (String, String) throws -> String) rethrows -> SecureMenuItem {
        var mapped = item
        mapped.fields = try item.fields.map { field in
            func map(_ value: String) throws -> String {
                // 添付ファイルはパスワードだけを包む。メモは、開かずに絞り込めるように残す
                if field.kind == .attachment, var attachment = SecureAttachment(value: value) {
                    guard needsMapping(attachment.password, field) else { return value }
                    attachment.password = try transform(attachment.password, field.fieldID)
                    return attachment.value
                }
                return needsMapping(value, field) ? try transform(value, field.fieldID) : value
            }
            let history = try field.history.map {
                SecureMenuItem.FieldHistoryEntry(value: try map($0.value), replacedAt: $0.replacedAt)
            }
            return field.updating(value: try map(field.value), history: history)
        }
        return mapped
    }

    /// - Parameter context: 値の置き場所（fieldID）。別の場所へ移し替えられたら開けないようにする
    private func seal(_ value: String, context: String) throws -> String {
        // 選択パネル用に暗号文のまま読んだものが戻ってきても、二重に包まない
        if Self.isSealed(value), (try? open(value, context: context)) != nil { return value }
        let box = try AES.GCM.seal(Data(value.utf8), using: valueKey, authenticating: Data(context.utf8))
        return try Self.sealedPrefix + box.combined.unwrapped().base64EncodedString()
    }

    private func open(_ value: String, context: String) throws -> String {
        guard Self.isSealed(value), let combined = Data(base64Encoded: String(value.dropFirst(Self.sealedPrefix.count))) else {
            throw SecureVault.VaultError.malformed
        }
        let plain = try AES.GCM.open(AES.GCM.SealedBox(combined: combined), using: valueKey,
                                     authenticating: Data(context.utf8))
        guard let text = String(data: plain, encoding: .utf8) else { throw SecureVault.VaultError.malformed }
        return text
    }
}

// MARK: - Helpers

extension SecureUserData {
    var hasCryptoPassword: Bool { !(cryptoPassword ?? "").isEmpty }
}

extension UUID {
    /// 16 バイトの並び（鍵の導出に使う）
    var data: Data { withUnsafeBytes(of: uuid) { Data($0) } }
}

extension Optional where Wrapped == Data {
    func unwrapped() throws -> Data {
        guard let self = self else { throw SecureVault.VaultError.malformed }
        return self
    }
}
