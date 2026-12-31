//
//  CodeSignService.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2018 Clipy Project.
//

import AppKit
import Foundation
import Security

/// アプリ自身の署名をデバイス固有の自己署名証明書で安定化させるサービス。
///
/// Developer ID で署名された配布版（`scripts/make_dmg.sh --developer-id`）では何もしない。
/// 署名はもともとバージョンをまたいで変わらず、上書きすると Apple の公証も無効になるため。
///
/// セキュアアイテムの Keychain ACL は「作成したアプリのコード署名」に紐付くため、
/// ad-hoc 署名のままではビルド（バージョン）のたびに別アプリと判定され、
/// 既存アイテムを読み出せなくなる。起動時に以下を行うことで、
/// 同じデバイス上ではバージョンによらず同一の署名を維持する。
///
/// 1. 既に本サービスの証明書か Developer ID で、Hardened Runtime 付きで署名済みなら何もしない
/// 2. ログインキーチェーンに証明書（"Thoth Local Signing"）があれば再利用し、
///    なければ生成してキーチェーンに保存する（デバイス上で一度だけ生成される）
/// 3. 自身の .app バンドルを再署名し（Hardened Runtime を付け、エンタイトルメントは引き継ぐ）、
///    アプリを再起動する
///
/// 初回のみ macOS の確認ダイアログ（証明書の信頼設定・署名鍵の使用許可）が
/// 表示されることがある。いずれかの手順が失敗した場合は ad-hoc 署名のまま起動を続ける。
final class CodeSignService {

    // MARK: - Constants

    /// キーチェーンに保存する証明書の Common Name（＝署名 identity 名）。
    /// Clipy 時代の証明書（"Clipy Local Signing"）とは独立した identity を使い、
    /// 旧 Clipy と Thoth を同時に運用できるようにする。
    /// 旧証明書で ACL が張られた Keychain エントリの移行読み出しでは
    /// macOS の許可ダイアログが表示されるので「常に許可」を選択すること
    static let certificateCommonName = "Thoth Local Signing"
    /// 再署名後の再起動時に付与する引数（再署名の無限ループ防止）
    static let resignedArgument = "--thoth-resigned"
    /// 再署名を無効化したい場合の引数（開発・デバッグ用）
    static let skipResignArgument = "--thoth-skip-resign"

    /// Developer ID Application の証明書で署名されていることを表すコード要件。
    /// 証明書の名前は誰でも名乗れるので、Apple のルートから続く証明書であることと、
    /// Developer ID の中間証明書・リーフに付く拡張（OID）で確かめる
    static let developerIDRequirement = "anchor apple generic"
        + " and certificate 1[field.1.2.840.113635.100.6.2.6]"
        + " and certificate leaf[field.1.2.840.113635.100.6.1.13]"

    /// 署名の種類
    enum Signer {
        /// デバイス固有の自己署名証明書（Thoth Local Signing）
        case localSigning
        /// Developer ID Application（配布版）
        case developerID
        /// ad-hoc 署名や、それ以外の証明書。バージョンが変わるとキーチェーンを読めなくなり得る
        case other

        /// バージョンが変わっても同じアプリと判定される署名か
        var isStable: Bool { return self != .other }
    }

    // MARK: - Public Interface

    /// 起動時に呼び出す。再署名が必要な場合は true を返し、重い処理
    /// （identity 生成・codesign --deep・再起動）を**バックグラウンドで**実行する。
    /// これらは数秒かかる外部コマンド実行のため、メインスレッドで行うと
    /// 起動を大きくブロックしてしまう。
    ///
    /// - Parameter onFailure: 再署名に失敗した場合にメインスレッドで呼ばれる。
    ///   呼び出し側はここで通常の起動処理を続行すること（現状の署名のまま動作する）。
    /// - Returns: 再署名して再起動を予約した場合 true。
    ///   呼び出し側は true の場合、以降の起動処理（特にアクセシビリティ確認などの
    ///   TCC 登録を伴う処理）をスキップすること。再署名前の ad-hoc バイナリが
    ///   TCC に登録されると、アクセシビリティ設定に重複エントリが増えてしまう。
    @discardableResult
    func ensureStableSignatureAtLaunch(onFailure: @escaping () -> Void) -> Bool {
        let processInfo = ProcessInfo.processInfo
        // ユニットテスト実行時はスキップする（再起動するとテストホストが終了してしまう）
        guard processInfo.environment["XCTestConfigurationFilePath"] == nil else { return false }
        let arguments = processInfo.arguments
        // 再起動後は成否に関わらず再試行しない（ループ防止）
        guard !arguments.contains(Self.resignedArgument), !arguments.contains(Self.skipResignArgument) else { return false }
        // 既に安定署名済み（Hardened Runtime 付き）なら何もしない（SecCode API によるインプロセス確認・軽量）
        let signing = currentSigningState()
        guard Self.needsResign(signer: signing.signer, hasHardenedRuntime: signing.hasHardenedRuntime) else {
            return false
        }

        let bundlePath = Bundle.main.bundlePath
        guard bundlePath.hasSuffix(".app"), FileManager.default.isWritableFile(atPath: bundlePath) else {
            NSLog("[CodeSignService] bundle is not writable, skip re-signing: \(bundlePath)")
            return false
        }

        DispatchQueue.global(qos: .userInitiated).async { [self] in
            guard ensureSigningIdentity() else {
                NSLog("[CodeSignService] failed to prepare signing identity, continue with current signature")
                DispatchQueue.main.async(execute: onFailure)
                return
            }
            guard resignBundle(at: bundlePath) else {
                NSLog("[CodeSignService] failed to re-sign bundle, continue with current signature")
                DispatchQueue.main.async(execute: onFailure)
                return
            }
            NSLog("[CodeSignService] re-signed successfully, relaunching")
            // NSApp.terminate を伴うためメインスレッドで再起動する
            DispatchQueue.main.async {
                Self.relaunch(bundlePath: bundlePath, launchArguments: Self.resignedArgument)
            }
        }
        return true
    }

    // MARK: - Signing Information

    /// 現在のバイナリが安定署名（Thoth Local Signing または Developer ID）で署名されているか。
    /// Keychain 項目（セキュアアイテム・DB 暗号鍵）は署名に紐づくため、
    /// ad-hoc 署名のまま Keychain に鍵を作成すると再署名後に読めなくなる。
    /// 鍵を新規作成する側はこのフラグで安定署名を確認すること。
    var isStablySigned: Bool {
        return currentSigningState().signer.isStable
    }

    /// 再署名が要るか（純粋関数のためユニットテスト可能）。
    ///
    /// 安定署名でも Hardened Runtime が付いていなければ付け直す。Hardened Runtime が無いと、
    /// 同じユーザーの他のプロセスが `DYLD_INSERT_LIBRARIES` などで Thoth にコードを注入でき、
    /// 注入されたコードは Thoth としてキーチェーンのセキュア情報を確認なしで読めてしまう。
    /// 付け直しても指定要件（識別子 + 証明書）は変わらないので、キーチェーンの ACL と
    /// アクセシビリティの許可はそのまま引き継がれる
    static func needsResign(signer: Signer, hasHardenedRuntime: Bool) -> Bool {
        return !signer.isStable || !hasHardenedRuntime
    }

    /// 署名の種類を決める（純粋関数のためユニットテスト可能）
    static func signer(commonName: String?, satisfiesDeveloperID: Bool) -> Signer {
        if satisfiesDeveloperID { return .developerID }
        return commonName == certificateCommonName ? .localSigning : .other
    }

    /// 現在実行中のバイナリの署名（種類と Hardened Runtime の有無）
    private func currentSigningState() -> (signer: Signer, hasHardenedRuntime: Bool) {
        var codeRef: SecCode?
        guard SecCodeCopySelf([], &codeRef) == errSecSuccess, let code = codeRef else { return (.other, false) }
        var staticCodeRef: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCodeRef) == errSecSuccess,
              let staticCode = staticCodeRef else { return (.other, false) }
        var infoRef: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard SecCodeCopySigningInformation(staticCode, flags, &infoRef) == errSecSuccess,
              let info = infoRef as? [String: Any] else { return (.other, false) }
        let codeFlags = (info[kSecCodeInfoFlags as String] as? NSNumber)?.uint32Value ?? 0
        let hasHardenedRuntime = (codeFlags & SecCodeSignatureFlags.runtime.rawValue) != 0
        let certificates = info[kSecCodeInfoCertificates as String] as? [SecCertificate]
        let commonName = certificates?.first.flatMap { SecCertificateCopySubjectSummary($0) as String? }
        let signer = Self.signer(commonName: commonName, satisfiesDeveloperID: Self.satisfiesDeveloperID(code))
        return (signer, hasHardenedRuntime)
    }

    /// 実行中のコードが Developer ID の要件を満たすか
    static func satisfiesDeveloperID(_ code: SecCode) -> Bool {
        var requirementRef: SecRequirement?
        guard SecRequirementCreateWithString(developerIDRequirement as CFString, [], &requirementRef) == errSecSuccess,
              let requirement = requirementRef else { return false }
        return SecCodeCheckValidity(code, [], requirement) == errSecSuccess
    }

    // MARK: - Signing Identity

    /// キーチェーンに署名 identity があれば再利用し、なければ生成する。
    private func ensureSigningIdentity() -> Bool {
        if findSigningIdentity() {
            NSLog("[CodeSignService] reusing existing signing identity in keychain")
            return true
        }
        NSLog("[CodeSignService] signing identity not found, creating a new one")
        return createSigningIdentity()
    }

    private func findSigningIdentity() -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassIdentity,
            kSecAttrLabel as String: Self.certificateCommonName,
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecReturnRef as String: true
        ]
        var result: AnyObject?
        return SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess
    }

    /// 自己署名のコード署名証明書を生成してログインキーチェーンに保存する。
    /// 生成は openssl(LibreSSL) で行い、`security import` でキーチェーンへ取り込む。
    private func createSigningIdentity() -> Bool {
        let fileManager = FileManager.default
        let workDirectory = fileManager.temporaryDirectory
            .appendingPathComponent("thoth-codesign-\(UUID().uuidString)", isDirectory: true)
        do {
            try fileManager.createDirectory(at: workDirectory, withIntermediateDirectories: true,
                                            attributes: [.posixPermissions: 0o700])
        } catch {
            NSLog("[CodeSignService] failed to create work directory: \(error)")
            return false
        }
        // 秘密鍵を含む一時ファイルは必ず削除する
        defer { try? fileManager.removeItem(at: workDirectory) }

        let configPath = workDirectory.appendingPathComponent("cert.cnf").path
        let keyPath = workDirectory.appendingPathComponent("key.pem").path
        let certificatePath = workDirectory.appendingPathComponent("cert.pem").path
        let identityPath = workDirectory.appendingPathComponent("identity.p12").path
        // p12 の一時パスフレーズ（インポート直後にファイルごと削除するため固定で問題ない）
        let passphrase = "thoth-local-signing"

        let config = """
        [req]
        distinguished_name = dn
        x509_extensions = v3_code
        prompt = no
        [dn]
        CN = \(Self.certificateCommonName)
        [v3_code]
        basicConstraints = critical,CA:FALSE
        keyUsage = critical,digitalSignature
        extendedKeyUsage = critical,codeSigning
        """
        do {
            try config.write(toFile: configPath, atomically: true, encoding: .utf8)
        } catch {
            NSLog("[CodeSignService] failed to write openssl config: \(error)")
            return false
        }

        // 1. 自己署名証明書と秘密鍵を生成（有効期間 10 年）
        guard runCommand("/usr/bin/openssl",
                         ["req", "-x509", "-newkey", "rsa:2048", "-sha256", "-days", "3650", "-nodes",
                          "-keyout", keyPath, "-out", certificatePath, "-config", configPath]) else { return false }
        // 2. identity(p12) 形式へ変換
        guard runCommand("/usr/bin/openssl",
                         ["pkcs12", "-export", "-inkey", keyPath, "-in", certificatePath,
                          "-out", identityPath, "-passout", "pass:\(passphrase)"]) else { return false }
        // 3. ログインキーチェーンへ取り込む（codesign から鍵を使えるように -T を指定）
        guard runCommand("/usr/bin/security",
                         ["import", identityPath, "-P", passphrase,
                          "-T", "/usr/bin/codesign"]) else { return false }
        // 4. コード署名用として信頼する（macOS の確認ダイアログが表示されることがある）
        guard runCommand("/usr/bin/security",
                         ["add-trusted-cert", "-r", "trustRoot", "-p", "codeSign", certificatePath]) else {
            NSLog("[CodeSignService] add-trusted-cert failed (user may have cancelled)")
            return false
        }
        return true
    }

    // MARK: - Re-sign & Relaunch

    private func resignBundle(at bundlePath: String) -> Bool {
        return runCommand("/usr/bin/codesign", Self.resignArguments(bundlePath: bundlePath))
    }

    /// 再署名の codesign 引数。Hardened Runtime（`--options runtime`）を付け、
    /// ビルド時のエンタイトルメント（カメラなど）を引き継ぐ。
    /// 引き継がないと、Hardened Runtime の下ではカメラが使えなくなる
    static func resignArguments(bundlePath: String) -> [String] {
        return ["--force", "--deep", "--options", "runtime", "--preserve-metadata=entitlements",
                "--sign", certificateCommonName, bundlePath]
    }

    /// 自身を終了してバンドルを起動し直す（再署名後の再起動や言語切替の反映に使用）。
    /// 旧インスタンスの終了を待ってから起動するため、シェル経由で遅延実行する。
    static func relaunch(bundlePath: String = Bundle.main.bundlePath, launchArguments: String = "") {
        let process = Process()
        // バンドルパスや引数をスクリプト文字列に直接埋め込むとシェルのメタ文字
        // （" ` $ ; など）が解釈され、パス次第でコマンドインジェクションの余地が生じる。
        // 値は位置パラメータ（$1/$2）として個別に渡し、シェルに解釈させない
        let script = "sleep 1; /usr/bin/open -n \"$1\"" + (launchArguments.isEmpty ? "" : " --args \"$2\"")
        process.arguments = ["-c", script, "--", bundlePath, launchArguments]
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        do {
            try process.run()
        } catch {
            NSLog("[CodeSignService] failed to schedule relaunch: \(error)")
            return
        }
        NSApp.terminate(nil)
    }

    // MARK: - Command Helper

    @discardableResult
    private func runCommand(_ executablePath: String, _ arguments: [String]) -> Bool {
        let result = CPYUtilities.runCommand(executablePath, arguments)
        guard result.status == 0 else {
            // 引数にはパスフレーズが含まれることがあるので、ログには出さない
            NSLog("[CodeSignService] \(executablePath) failed (status \(result.status)): \(result.output)")
            return false
        }
        return true
    }
}
