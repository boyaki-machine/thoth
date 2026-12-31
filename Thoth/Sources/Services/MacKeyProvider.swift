//
//  MacKeyProvider.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import CryptoKit
import Foundation
import LocalAuthentication
import Security

/// データ鍵を、この Mac の鍵で包む・開く（テストでは、鍵を持たない環境でも動く実装に差し替える）
protocol MacKeyProviding {
    var isAvailable: Bool { get }
    /// 新しい鍵を作り、それでデータ鍵を包む。本人確認は要らない
    func wrap(_ dataKey: SymmetricKey, vaultID: UUID) throws -> SecureVault.MacKeySlot
    /// - Parameter context: 認証済みのコンテキスト。nil なら、認証画面を出さずに失敗する
    func unwrap(_ slot: SecureVault.MacKeySlot, vaultID: UUID, context: LAContext?) throws -> SymmetricKey
}

/// Secure Enclave の鍵を使う実装。
///
/// 鍵は Secure Enclave の外に出ず、**使うたびに Secure Enclave が本人確認を求める**
/// （Touch ID かログインパスワード）。アプリの中の判定と違い、キーチェーンのファイルを盗んでも、
/// アプリを改造しても、この確認は飛ばせない。
///
/// 指紋の登録状態には結び付けない。指紋を足したり消したりしただけで開けなくなるのを避けるため。
///
/// macOS 26 以降では耐量子の ML-KEM-1024 も併用する。両方の鍵を開かないとデータ鍵は得られないので、
/// どちらか一方が破られても守られる。
struct SecureEnclaveKeyProvider: MacKeyProviding {

    /// 使うときに本人確認を求めるか。テストで認証画面を出さないためだけに false にする
    var requiresUserPresence = true

    var isAvailable: Bool { SecureEnclave.isAvailable }

    func wrap(_ dataKey: SymmetricKey, vaultID: UUID) throws -> SecureVault.MacKeySlot {
        let accessControl = try makeAccessControl()
        let p256Key = try SecureEnclave.P256.KeyAgreement.PrivateKey(accessControl: accessControl)
        let ephemeral = P256.KeyAgreement.PrivateKey()
        var secret = try ephemeral.sharedSecretFromKeyAgreement(with: p256Key.publicKey).withUnsafeBytes { Data($0) }
        var mlkemKey: Data?, mlkemCiphertext: Data?
        if #available(macOS 26.0, *) {
            let key = try SecureEnclave.MLKEM1024.PrivateKey(accessControl: accessControl)
            let encapsulated = try key.publicKey.encapsulate()
            secret += encapsulated.sharedSecret.withUnsafeBytes { Data($0) }
            mlkemKey = key.dataRepresentation
            mlkemCiphertext = encapsulated.encapsulated
        }
        let ephemeralKey = ephemeral.publicKey.x963Representation
        let wrappingKey = Self.wrappingKey(secret: secret, vaultID: vaultID,
                                           transcript: [p256Key.dataRepresentation, ephemeralKey, mlkemKey, mlkemCiphertext])
        let sealed = try AES.GCM.seal(dataKey.withUnsafeBytes { Data($0) }, using: wrappingKey, authenticating: vaultID.data)
        return SecureVault.MacKeySlot(p256Key: p256Key.dataRepresentation, p256Ephemeral: ephemeralKey, mlkemKey: mlkemKey,
                                      mlkemCiphertext: mlkemCiphertext, wrappedKey: try sealed.combined.unwrapped())
    }

    func unwrap(_ slot: SecureVault.MacKeySlot, vaultID: UUID, context: LAContext?) throws -> SymmetricKey {
        do {
            let context = context ?? Self.nonInteractiveContext()
            let p256Key = try SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation: slot.p256Key,
                                                                         authenticationContext: context)
            let ephemeral = try P256.KeyAgreement.PublicKey(x963Representation: slot.p256Ephemeral)
            var secret = try p256Key.sharedSecretFromKeyAgreement(with: ephemeral).withUnsafeBytes { Data($0) }
            if let mlkemKey = slot.mlkemKey, let ciphertext = slot.mlkemCiphertext {
                guard #available(macOS 26.0, *) else { throw SecureVault.VaultError.macKeyUnavailable }
                let key = try SecureEnclave.MLKEM1024.PrivateKey(dataRepresentation: mlkemKey, authenticationContext: context)
                secret += try key.decapsulate(ciphertext).withUnsafeBytes { Data($0) }
            }
            let wrappingKey = Self.wrappingKey(secret: secret, vaultID: vaultID,
                                               transcript: [slot.p256Key, slot.p256Ephemeral, slot.mlkemKey, slot.mlkemCiphertext])
            return SymmetricKey(data: try AES.GCM.open(AES.GCM.SealedBox(combined: slot.wrappedKey), using: wrappingKey,
                                                       authenticating: vaultID.data))
        } catch where (error as NSError).domain == LAErrorDomain {
            throw SecureVault.VaultError.authenticationRequired
        } catch {
            NSLog("[SecureEnclaveKeyProvider] unwrap failed: \((error as NSError).domain) \((error as NSError).code)")
            throw SecureVault.VaultError.macKeyUnavailable
        }
    }

    // MARK: - Helpers

    private func makeAccessControl() throws -> SecAccessControl {
        var flags: SecAccessControlCreateFlags = .privateKeyUsage
        if requiresUserPresence { flags.insert(.userPresence) }
        guard let control = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, flags, nil) else {
            throw SecureVault.VaultError.macKeyUnavailable
        }
        return control
    }

    private static func nonInteractiveContext() -> LAContext {
        let context = LAContext()
        context.interactionNotAllowed = true
        return context
    }

    /// 2 つの鍵の結果を合わせて、包む鍵を作る。やり取りした値も混ぜ、すり替えられたら開けないようにする
    private static func wrappingKey(secret: Data, vaultID: UUID, transcript: [Data?]) -> SymmetricKey {
        var hash = SHA256()
        for part in transcript.map({ $0 ?? Data() }) {
            withUnsafeBytes(of: UInt32(part.count).bigEndian) { hash.update(bufferPointer: $0) }
            hash.update(data: part)
        }
        return HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: secret), salt: vaultID.data,
                                      info: Data("Thoth vault v1 mac".utf8) + Data(hash.finalize()), outputByteCount: 32)
    }
}
