import CryptoKit
import Foundation
import LocalAuthentication
import Nimble
import Quick
@testable import Thoth

/// Secure Enclave の代わりに、メモリ上の鍵を使う（鍵を持たない環境と、壊れた鍵の再現に使う）
final class SoftwareMacKeys: MacKeyProviding {
    var isAvailable = true
    /// false にすると「別の Mac に移した」のと同じく、包んだ鍵を開けなくなる
    var isUsable = true
    private(set) var unwrapCount = 0
    private var key = SymmetricKey(size: .bits256)

    func replaceKey() { key = SymmetricKey(size: .bits256) }

    func wrap(_ dataKey: SymmetricKey, vaultID: UUID) throws -> SecureVault.MacKeySlot {
        let sealed = try AES.GCM.seal(dataKey.withUnsafeBytes { Data($0) }, using: key, authenticating: vaultID.data)
        return SecureVault.MacKeySlot(p256Key: Data(), p256Ephemeral: Data(), mlkemKey: nil, mlkemCiphertext: nil,
                                      wrappedKey: try sealed.combined.unwrapped())
    }

    func unwrap(_ slot: SecureVault.MacKeySlot, vaultID: UUID, context: LAContext?) throws -> SymmetricKey {
        unwrapCount += 1
        guard isUsable, let raw = try? AES.GCM.open(AES.GCM.SealedBox(combined: slot.wrappedKey), using: key,
                                                    authenticating: vaultID.data) else {
            throw SecureVault.VaultError.macKeyUnavailable
        }
        return SymmetricKey(data: raw)
    }
}

class SecureVaultSpec: QuickSpec {

    static let totpSecret = "otpauth://totp/AWS:alice?secret=JBSWY3DPEHPK3PXP"
    /// 種別・マスク・履歴・日時がひととおり入ったデータ
    static let sample = SecureUserData(items: [
        SecureMenuItem(itemID: "i1", title: "AWS", fields: [
            SecureMenuItem.Field(fieldID: "f-id", label: "ID", value: "alice@example.com"),
            SecureMenuItem.Field(fieldID: "f-pw", label: "PW", value: "masked-value-1", isPassword: true, history: [
                SecureMenuItem.FieldHistoryEntry(value: "old-masked-value", replacedAt: Date(timeIntervalSince1970: 1_700_000_000.25))
            ]),
            SecureMenuItem.Field(fieldID: "f-totp", label: "TOTP", value: totpSecret, kind: .totp),
            SecureMenuItem.Field(fieldID: "f-url", label: "URL", value: "https://example.com", kind: .url),
            SecureMenuItem.Field(fieldID: "f-note", label: "メモ", value: "1 行目\n2 行目", kind: .note)
        ], displayOrder: 0)
    ], cryptoPassword: "fingerprint-password")

    override class func spec() {
        recoveryKeySpecs()
        formatSpecs()
        valueSealingSpecs()
        secureEnclaveSpecs()
    }

    static func makeVault(_ userData: SecureUserData = sample, key: RecoveryKey = RecoveryKey())
        -> (vault: SecureVault, session: SecureVaultSession)? {
        return try? SecureVault.create(userData, recoveryKey: key, macKeys: SoftwareMacKeys())
    }

    // MARK: - Recovery key

    private static func recoveryKeySpecs() {
        describe("回復キー") {

            it("表示した文字列から元に戻る") {
                for _ in 0..<50 {
                    let key = RecoveryKey()
                    expect(try? RecoveryKey(parsing: key.text)) == key
                    expect(key.secret.count) == 20
                }
            }

            it("4 文字ずつ 9 組で、見間違えやすい文字を使わない") {
                let text = RecoveryKey().text
                expect(text.split(separator: "-").map(\.count)) == Array(repeating: 4, count: 9)
                expect(text.rangeOfCharacter(from: CharacterSet(charactersIn: "ILOU"))) == nil
            }

            it("毎回違うものを作る") {
                expect(RecoveryKey()) != RecoveryKey()
            }

            // 形式を変えると、利用者が控えた回復キーが使えなくなる
            it("文字列の形式が変わらない（値は別の実装で計算したもの）") {
                let key = try? RecoveryKey(parsing: "0000-0000-0000-0000-0000-0000-0000-0000-8328")
                expect(key?.secret) == Data(repeating: 0, count: 20)
                let another = try? RecoveryKey(parsing: "0410-6105-0R3G-G28A-1C60-T3GF-208H-44RM-076Y")
                expect(another?.secret) == Data(1...20)
            }

            it("区切り・空白・小文字・全角・見間違えやすい文字の違いを吸収する") {
                let key = RecoveryKey()
                let plain = key.text.replacingOccurrences(of: "-", with: "")
                let variants = [plain, plain.lowercased(), " \(key.text)\n", key.text.replacingOccurrences(of: "-", with: " "),
                                key.text.applyingTransform(.fullwidthToHalfwidth, reverse: true) ?? "",
                                key.text.replacingOccurrences(of: "0", with: "O").replacingOccurrences(of: "1", with: "l")]
                for variant in variants {
                    expect(try? RecoveryKey(parsing: variant)) == key
                }
            }

            it("1 文字の打ち間違いと、文字数の過不足を見分ける") {
                let text = "0000-0000-0000-0000-0000-0000-0000-0000-8328"
                expect { try RecoveryKey(parsing: "2" + text.dropFirst()) }.to(throwError(RecoveryKey.ParseError.mistyped))
                expect { try RecoveryKey(parsing: "U" + text.dropFirst()) }.to(throwError(RecoveryKey.ParseError.mistyped))
                expect { try RecoveryKey(parsing: String(text.dropLast())) }.to(throwError(RecoveryKey.ParseError.wrongLength))
                expect { try RecoveryKey(parsing: text + "0") }.to(throwError(RecoveryKey.ParseError.wrongLength))
                expect { try RecoveryKey(parsing: "") }.to(throwError(RecoveryKey.ParseError.wrongLength))
            }
        }
    }

    // MARK: - Format

    private static func formatSpecs() {
        describe("保護した保存形式") {

            it("保存して読み直しても、中身がすべて元に戻る") {
                guard let made = makeVault(), let data = try? made.vault.serialized(),
                      let vault = try? SecureVault(serialized: data) else { return fail("create failed") }
                let opened = try? made.session.openAll(vault)
                expect(opened?.items) == sample.items
                expect(opened?.cryptoPassword) == sample.cryptoPassword
            }

            it("保存したデータに平文が残らない") {
                guard let data = try? makeVault()?.vault.serialized() else { return fail("create failed") }
                for word in ["AWS", "alice", "masked-value", "JBSWY3DPEHPK3PXP", "example.com", "fingerprint-password", "f-pw"] {
                    expect(data.range(of: Data(word.utf8))) == nil
                }
            }

            // v1.6.6 以前は、JSON として読めれば欠けたキーを補って 0 件と解釈し、次の保存で消してしまう。
            // 読めなければ「破損」として書き込みを止める
            it("旧版の読み方では解釈できない") {
                guard let data = try? makeVault()?.vault.serialized() else { return fail("create failed") }
                expect(try? JSONDecoder().decode(SecureUserData.self, from: data)) == nil
                expect(try? JSONDecoder().decode([SecureMenuItem].self, from: data)) == nil
                expect(SecureVault.isVault(data)) == true
            }

            it("平文の JSON を、保護した形式と間違えない") {
                guard let data = try? JSONEncoder().encode(sample) else { return fail("encode failed") }
                expect(SecureVault.isVault(data)) == false
                expect(SecureVault.isVault(Data())) == false
            }

            // 将来の版が書いたものを、旧い形式の JSON と取り違えて上書きしない
            it("知らない版の番号は、保護した形式と判別したうえで読み取りを断る") {
                guard var data = try? makeVault()?.vault.serialized() else { return fail("create failed") }
                data[SecureVault.magic.count - 1] = 2
                expect(SecureVault.isVault(data)) == true
                expect { try SecureVault(serialized: data) }.to(throwError(SecureVault.VaultError.malformed))
            }

            it("回復キーで開ける。違う回復キーでは開けない") {
                let key = RecoveryKey()
                guard let made = makeVault(key: key) else { return fail("create failed") }
                expect(try? made.vault.open(with: key).openAll(made.vault).items) == sample.items
                expect { try made.vault.open(with: RecoveryKey()) }.to(throwError(SecureVault.VaultError.wrongRecoveryKey))
            }

            it("暗号化していない部分を書き換えると開けない") {
                guard let made = makeVault() else { return fail("create failed") }
                var changed = made.vault
                changed.contents.hasCryptoPassword.toggle()
                expect { try made.session.openAll(changed) }.to(throwError())
            }

            it("別の回に作った中身とは混ぜられない") {
                guard let first = makeVault(), let second = makeVault() else { return fail("create failed") }
                var mixed = first.vault
                mixed.contents.body = second.vault.contents.body
                expect { try first.session.openAll(mixed) }.to(throwError())
                expect { try second.session.openAll(first.vault) }.to(throwError())
            }
        }
    }

    // MARK: - Values

    private static func valueSealingSpecs() {
        describe("値の二重の暗号化") {

            func field(_ id: String, in userData: SecureUserData?) -> SecureMenuItem.Field? {
                return userData?.items.first?.fields.first { $0.fieldID == id }
            }

            it("全体を解いただけでは、マスクした値・TOTP・履歴・指紋パスワードは読めない") {
                guard let made = makeVault(), let body = try? made.session.openBody(made.vault) else { return fail("open failed") }
                for id in ["f-pw", "f-totp"] {
                    expect(SecureVaultSession.isSealed(field(id, in: body)?.value ?? "")) == true
                }
                expect(SecureVaultSession.isSealed(field("f-pw", in: body)?.history.first?.value ?? "")) == true
                expect(SecureVaultSession.isSealed(body.cryptoPassword ?? "")) == true
            }

            // 選択パネルの絞り込みと表示は、開かずに行う
            it("検索の対象になる値と項目名は、そのまま読める") {
                guard let made = makeVault(), let body = try? made.session.openBody(made.vault) else { return fail("open failed") }
                for id in ["f-id", "f-url", "f-note"] {
                    expect(field(id, in: body)?.value) == field(id, in: sample)?.value
                }
                expect(SecureItemSearch.filter(body.items, query: "alice").count) == 1
                expect(body.items.first?.title) == "AWS"
            }

            it("使うときに 1 つずつ開ける") {
                guard let made = makeVault(), let body = try? made.session.openBody(made.vault) else { return fail("open failed") }
                let opener = SecureValueOpener(session: made.session)
                expect(field("f-pw", in: body).flatMap(opener.value)) == "masked-value-1"
                expect(field("f-totp", in: body).flatMap(opener.value)) == totpSecret
                expect(field("f-id", in: body).flatMap(opener.value)) == "alice@example.com"
            }

            it("別のフィールドの値とすり替えると開けない") {
                guard let made = makeVault(), let body = try? made.session.openBody(made.vault),
                      let password = field("f-pw", in: body), let totp = field("f-totp", in: body) else { return fail("open failed") }
                expect(SecureValueOpener(session: made.session).value(of: password.updating(value: totp.value))) == nil
            }

            // 暗号文の目印で始まる値を利用者が入れても、開けなくなったり化けたりしない
            it("目印と同じ並びで始まる値も、元に戻る") {
                let odd = SecureVaultSession.sealedPrefix + "abc"
                let userData = SecureUserData(items: [SecureMenuItem(itemID: "i", title: "t", fields: [
                    SecureMenuItem.Field(fieldID: "note", label: "n", value: odd, kind: .note),
                    SecureMenuItem.Field(fieldID: "pw", label: "p", value: odd, isPassword: true)
                ])])
                guard let made = makeVault(userData) else { return fail("create failed") }
                expect(try? made.session.openAll(made.vault).items) == userData.items
            }

            it("暗号文のまま戻ってきた値を、二重に包まない") {
                guard let made = makeVault(), let body = try? made.session.openBody(made.vault) else { return fail("open failed") }
                var vault = made.vault
                guard let resealed = try? made.session.sealBody(body) else { return fail("seal failed") }
                vault.contents.body = resealed
                expect(try? made.session.openAll(vault).items) == sample.items
            }
        }
    }

    // MARK: - Secure Enclave

    /// 実物の Secure Enclave を使う（認証画面は出さない）。無い環境では飛ばす
    private static func secureEnclaveSpecs() {
        describe("Secure Enclave の鍵") {
            guard SecureEnclaveKeyProvider().isAvailable else { return }
            let vaultID = UUID()
            let dataKey = SymmetricKey(size: .bits256)

            it("包んだ鍵を開くと元に戻る") {
                let provider = SecureEnclaveKeyProvider(requiresUserPresence: false)
                guard let slot = try? provider.wrap(dataKey, vaultID: vaultID) else { return fail("wrap failed") }
                expect(try? provider.unwrap(slot, vaultID: vaultID, context: nil)) == dataKey
                expect(slot.wrappedKey.range(of: dataKey.withUnsafeBytes { Data($0) })) == nil
            }

            it("macOS 26 以降では、耐量子の鍵も併用する") {
                guard #available(macOS 26.0, *) else { return }
                let provider = SecureEnclaveKeyProvider(requiresUserPresence: false)
                guard let slot = try? provider.wrap(dataKey, vaultID: vaultID),
                      let other = try? provider.wrap(dataKey, vaultID: vaultID) else { return fail("wrap failed") }
                expect(slot.mlkemKey) != nil
                // 片方の鍵だけでは開けない
                for mixed in [
                    SecureVault.MacKeySlot(p256Key: slot.p256Key, p256Ephemeral: slot.p256Ephemeral, mlkemKey: nil,
                                           mlkemCiphertext: nil, wrappedKey: slot.wrappedKey),
                    SecureVault.MacKeySlot(p256Key: other.p256Key, p256Ephemeral: other.p256Ephemeral, mlkemKey: slot.mlkemKey,
                                           mlkemCiphertext: slot.mlkemCiphertext, wrappedKey: slot.wrappedKey)
                ] {
                    expect { try provider.unwrap(mixed, vaultID: vaultID, context: nil) }
                        .to(throwError(SecureVault.VaultError.macKeyUnavailable))
                }
            }

            // 別の Mac に移すと、鍵の控えは開けない。認証の失敗と区別できないと、回復キーを案内できない
            it("鍵の控えが壊れていれば、この Mac の鍵では開けないと分かる") {
                let provider = SecureEnclaveKeyProvider(requiresUserPresence: false)
                guard let slot = try? provider.wrap(dataKey, vaultID: vaultID) else { return fail("wrap failed") }
                var key = slot.p256Key
                key[key.count / 2] ^= 0xff
                let broken = SecureVault.MacKeySlot(p256Key: key, p256Ephemeral: slot.p256Ephemeral, mlkemKey: slot.mlkemKey,
                                                    mlkemCiphertext: slot.mlkemCiphertext, wrappedKey: slot.wrappedKey)
                expect { try provider.unwrap(broken, vaultID: vaultID, context: nil) }
                    .to(throwError(SecureVault.VaultError.macKeyUnavailable))
            }

            it("本番の設定では、本人確認なしに開けない") {
                let provider = SecureEnclaveKeyProvider()
                expect(provider.requiresUserPresence) == true
                guard let slot = try? provider.wrap(dataKey, vaultID: vaultID) else { return fail("wrap failed") }
                expect { try provider.unwrap(slot, vaultID: vaultID, context: nil) }
                    .to(throwError(SecureVault.VaultError.authenticationRequired))
            }
        }
    }
}
