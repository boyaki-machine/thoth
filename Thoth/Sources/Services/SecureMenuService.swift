//
//  SecureMenuService.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2018 Clipy Project.
//

import Foundation
import LocalAuthentication
import Security

/// セキュアメニューのアイテム（パスワード等の機微情報）と指紋パスワードを
/// macOS Keychain で管理し、Touch ID / パスワード認証を提供するサービス。
///
/// ## 認証と Keychain 保護の設計（トレードオフ）
/// - 認証（LAContext.evaluatePolicy）に成功したコンテキストは保持され、
///   以降の Keychain 読み出しに `kSecUseAuthenticationContext` で紐付けられる。
/// - エントリの新規作成時は `.userPresence` ACL 付き（data protection keychain）での
///   保存をプローブする。成功した環境では **OS が読み出しごとに在席確認を強制** し、
///   アプリコードの改変では迂回できない保護になる。
/// - ただし data protection keychain は application-identifier エンタイトルメントを要求し、
///   本アプリの ad-hoc / 自己署名（CodeSignService による署名安定化）では
///   `errSecMissingEntitlement` で失敗するため、従来のファイルベース Keychain に
///   自動フォールバックする。この場合の実効的な保護は
///   「CodeSignService による署名の安定化 + アプリ内の LAContext 認証ゲート」となる。
///   Developer ID 署名へ移行すれば ACL 保護が自動的に有効になる。
final class SecureMenuService {

    // MARK: - Constants

    static let defaultKeychainService = Constants.Storage.current.secureMenuKeychainService
    /// Clipy 時代のサービス名（改名移行用）。移行後もバックアップとしてエントリを残す
    static let legacyKeychainService = Constants.Storage.current.legacySecureMenuKeychainService
    /// ユーザー由来の機微情報（セキュアアイテム + 指紋パスワード）を
    /// SecureUserData としてひとつにまとめた Keychain エントリのキー。
    /// 1エントリ = 1回の "Allow" ダイアログで済む。
    static let userDataKey = "user-data"
    /// 旧形式（〜v1）: セキュアアイテムのみを保存していたエントリのキー。移行元として参照する
    static let legacyItemsKey = "all-items"
    /// 旧形式（〜v1）: 指紋パスワードを保存していたエントリのキー。移行元として参照する
    static let legacyCryptoPasswordKey = "crypto-password"

    /// Keychain エントリの service 名。テストでは専用の名前を注入して本番データと分離する。
    /// キーチェーンのサービス名（SecureMenuService+Keychain.swift から使うため private にしない。外から使わないこと）
    let keychainService: String
    /// キーチェーンの読み出し。読めない状態をテストで再現するために差し替える
    var copyMatching: (CFDictionary, UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus = SecItemCopyMatching

    /// 直近の `loadAllItems()` がアクセス拒否等で失敗した場合 true（「アイテム 0 件」との区別に使う）。
    /// ad-hoc 署名ビルドではバイナリが変わるたびに Keychain の ACL 上は「別アプリ」と
    /// 判定されるため、既存エントリの読み出しが拒否されることがある。
    /// この状態のまま保存すると既存データを上書き消去してしまうため、`saveAllItems` はガードする。
    /// （テストから拒否状態を再現できるよう setter は internal にしている）
    var isKeychainAccessDenied = false

    /// 直近に成功した認証のコンテキスト。Keychain クエリに `kSecUseAuthenticationContext` で
    /// 引き渡し、認証結果と Keychain 読み出しを OS レベルで紐付ける。
    /// ACL 付きエントリ（後述のプローブが成功した環境）では、このコンテキストが無いと
    /// 読み出し時に OS が再認証を要求する＝アプリのロジックを迂回しても値を取れない。
    private var authenticatedContext: LAContext?

    /// Keychain クエリへ添付する評価済みコンテキスト。
    ///
    /// **猶予期間を過ぎていたら OS 側のコンテキストも破棄する。** 保持したままだと、
    /// アプリを常駐させている間ずっと OS レベルの認証状態が有効に残り続け、
    /// アプリ内の再認証ゲートを迂回できる余地が広がる
    /// SecureMenuService+Keychain.swift から使うため private にしない（外から使わないこと）
    func currentAuthenticationContext() -> LAContext? {
        guard let context = authenticatedContext else { return nil }
        guard isWithinAuthenticationGrace else {
            context.invalidate()
            authenticatedContext = nil
            return nil
        }
        return context
    }

    /// 認証が済んでいて、猶予期間の中にいるか
    var isWithinAuthenticationGrace: Bool {
        guard let lastAuthenticated = lastAuthenticatedDate else { return false }
        return Date().timeIntervalSince(lastAuthenticated) < Self.authenticationGracePeriod
    }

    // MARK: - Vault State（強化した保護。処理は SecureMenuService+Vault.swift）

    /// データ鍵を、この Mac の鍵で包む・開く処理
    let macKeys: MacKeyProviding
    /// 開いた鍵。認証の猶予期間だけここで持つ
    var graceVaultSession: SecureVaultSession?
    /// 誰かが持っている間だけ残る、開いた鍵。ウィンドウや選択パネルは、開いている間
    /// `SecureVaultSession` を自分で持つことで、猶予が過ぎても認証をやり直さずに読み書きできる
    weak var sharedVaultSession: SecureVaultSession?
    /// 直近の読み出しで、この Mac の鍵では開けず、回復キーが要ると分かった場合 true
    var needsRecoveryKey = false

    /// 認証状態を明示的に破棄する（ウィンドウを閉じたときなど）
    func invalidateAuthentication() {
        graceVaultSession = nil
        authenticatedContext?.invalidate()
        authenticatedContext = nil
        lastAuthenticatedDate = nil
    }

    deinit {
        authenticatedContext?.invalidate()
    }

    /// 認証成功からこの秒数以内の再認証は省略する（猶予期間）。
    /// ID → パスワード → TOTP のように短時間に連続してセキュアアイテムを
    /// 選択するユースケースで、選択のたびに Touch ID を要求しないための UX 措置。
    /// 猶予は「実際に認証が成功した時刻」から固定で、省略のたびに延長はしない
    /// （延長型にすると使い続ける限り無期限に認証が省略されてしまうため）。
    static let authenticationGracePeriod: TimeInterval = 30

    /// 直近で認証が成功した時刻（テストから注入できるよう internal）
    var lastAuthenticatedDate: Date?

    /// セキュアアイテムが変更されるたびに増える通し番号。
    /// 複数のウィンドウが同じサービスを共有するため、「自分が起こした変更か」を
    /// この番号で判定する（自分の保存で再読込が走ると入力中のフォーカスが飛ぶ）
    private(set) var itemsChangeToken: Int = 0

    /// セキュアアイテムが変更されたことを知らせる。
    /// 変更経路は `saveAllItems`（保存・削除・並べ替え）と `deleteAllItems` の 2 つ。
    /// 新しい変更経路を足す場合は必ず `postItemsDidChange()` を呼ぶこと
    func postItemsDidChange() {
        itemsChangeToken += 1
        NotificationCenter.default.post(name: .secureItemsDidChange, object: self)
    }

    // MARK: - Initialize

    init(keychainService: String = SecureMenuService.defaultKeychainService,
         macKeys: MacKeyProviding = SecureEnclaveKeyProvider()) {
        self.keychainService = keychainService
        self.macKeys = macKeys
    }

    // MARK: - Authentication

    func authenticate(reason: String, completion: @escaping (Bool) -> Void) {
        // 猶予期間内は再認証を省略する（completion は他の経路と同様に非同期で呼ぶ）
        if isWithinAuthenticationGrace {
            DebugLog.shared.record(.secureAuthenticationSkipped)
            DispatchQueue.main.async { completion(true) }
            return
        }
        // 猶予切れ。古い評価済みコンテキストを破棄してから改めて評価する
        invalidateAuthentication()

        let context = LAContext()
        var error: NSError?
        let policy = LAPolicy.deviceOwnerAuthentication

        guard context.canEvaluatePolicy(policy, error: &error) else {
            DebugLog.shared.record(.secureAuthenticationUnavailable(code: error?.code ?? 0))
            #if DEBUG
            NSLog("[SecureMenuService] authenticate: canEvaluatePolicy failed: \(String(describing: error))")
            #endif
            DispatchQueue.main.async { completion(false) }
            return
        }
        #if DEBUG
        NSLog("[SecureMenuService] authenticate: starting evaluatePolicy")
        #endif

        DebugLog.shared.record(.secureAuthenticationRequested)
        context.evaluatePolicy(policy, localizedReason: reason) { success, authError in
            if let authError = authError as NSError? {
                DebugLog.shared.record(.secureAuthenticationError(isLocalAuthenticationError: authError.domain == LAErrorDomain, code: authError.code))
            }
            #if DEBUG
            if let authError = authError {
                NSLog("[SecureMenuService] authenticate: evaluatePolicy error: \(authError)")
            }
            #endif
            DispatchQueue.main.async {
                // 評価済みコンテキストを保持し、以降の Keychain 読み出しに紐付ける
                self.authenticatedContext = success ? context : nil
                // 猶予期間の起点を記録する（失敗時はクリア）
                self.lastAuthenticatedDate = success ? Date() : nil
                completion(success)
            }
        }
    }

    // MARK: - User Data (user-data エントリの読み書き)

    /// user-data エントリを読み込む。存在しない場合は旧 2 エントリ
    /// （all-items / crypto-password）からの移行を試みる。
    ///
    /// 「読み出しには成功したが内容を解釈できない」場合は `errSecDecode` を返す。
    /// ここで `errSecSuccess` + nil を返すと、呼び出し側のガード
    /// （`status == errSecSuccess || status == errSecItemNotFound`）を素通りして
    /// 「アイテム 0 件」として扱われ、直後の保存で読めなかったデータを
    /// 空で上書きしてしまう。破損は「読めなかった」と同義に扱い、書き込みを禁止する
    ///
    /// - Parameter opensValues: 強化した保護がオンのとき、マスクした値なども開くか。
    ///   false なら暗号文のまま返す（選択パネル用。`SecureValueOpener` で 1 つずつ開く）
    func loadUserData(opensValues: Bool = true) -> (status: OSStatus, userData: SecureUserData?) {
        needsRecoveryKey = false
        let (status, raw) = readEntry(account: Self.userDataKey)
        if status == errSecSuccess {
            guard let raw = raw else {
                NSLog("[SecureMenuService] loadUserData: entry found but returned no data")
                return (errSecDecode, nil)
            }
            if SecureVault.isVault(raw) { return loadVault(raw, opensValues: opensValues) }
            guard let decoded = try? JSONDecoder().decode(SecureUserData.self, from: raw) else {
                NSLog("[SecureMenuService] loadUserData: decode failed (\(raw.count) bytes), treating as unreadable")
                return (errSecDecode, nil)
            }
            return (status, decoded)
        }
        guard status == errSecItemNotFound else { return (status, nil) }
        return migrateLegacyUserData()
    }

    func writeUserData(_ userData: SecureUserData) -> Bool {
        let (status, current) = readEntry(account: Self.userDataKey)
        // 強化した保護がオンなら、その形式のまま書く。平文の JSON で上書きしない
        if status == errSecSuccess, let current = current, SecureVault.isVault(current) {
            return writeVault(userData, replacing: current)
        }
        // 今の形式が分からないまま書くと、強化した保護のデータを平文で置き換えるおそれがある
        guard status == errSecSuccess || status == errSecItemNotFound else {
            NSLog("[SecureMenuService] writeUserData: rejected because the entry is not readable (status \(status))")
            return false
        }
        guard let data = try? JSONEncoder().encode(userData) else { return false }
        return writeUserDataEntry(data)
    }

    /// user-data エントリへそのまま書く
    func writeUserDataEntry(_ data: Data) -> Bool {
        return writeEntry(account: Self.userDataKey, label: Self.userDataLabel(for: data), data: data)
    }

    // MARK: - Keychain CRUD

    func loadAllItems() -> [SecureMenuItem] {
        return loadItems(opensValues: true)
    }

    /// - Parameter opensValues: `loadUserData(opensValues:)` を参照。false で読んだものを保存に使わないこと
    func loadItems(opensValues: Bool) -> [SecureMenuItem] {
        let (status, userData) = loadUserData(opensValues: opensValues)
        #if DEBUG
        NSLog("[SecureMenuService] loadAllItems: status=\(status)")
        #endif
        // 「エントリが存在しない」以外の失敗は読み出し不能として記録する。
        // - アクセス拒否（バイナリ更新により Keychain ACL の照合に失敗した場合など）
        // - errSecDecode: 読めたが解釈できない（破損、または未知の形式で保存された
        //   データを古いバイナリで読んだ場合）
        // どちらも「既存データを空で上書きしてはいけない」状態なので同じ扱いにする
        isKeychainAccessDenied = (status != errSecSuccess && status != errSecItemNotFound)

        guard let userData = userData else {
            if isKeychainAccessDenied {
                NSLog("[SecureMenuService] loadAllItems: keychain access failed with status \(status)")
            }
            return []
        }
        return userData.items.sorted { $0.displayOrder < $1.displayOrder }
    }

    func save(_ item: SecureMenuItem) -> Bool {
        return save([item])
    }

    /// 複数アイテムをまとめて保存する（Keychain への読み書きと変更通知は 1 回）。
    ///
    /// 1 件ずつ `save(_:)` を呼ぶと件数分の読み書きが走り、そのたびに変更通知が飛んで
    /// 各ウィンドウが再読込するため、インポートのような一括処理では極端に遅くなる
    @discardableResult
    func save(_ newItems: [SecureMenuItem]) -> Bool {
        guard !newItems.isEmpty else { return true }
        var items = loadAllItems()
        // 新規追加の displayOrder は末尾に積む
        var maxOrder = items.map { $0.displayOrder }.max() ?? -1
        for item in newItems {
            if let index = items.firstIndex(where: { $0.itemID == item.itemID }) {
                // 上書き時は各フィールドの Val 変更履歴を引き継ぎ・追記する
                items[index] = mergeFieldHistories(oldItem: items[index], newItem: item)
            } else {
                maxOrder += 1
                items.append(SecureMenuItem(itemID: item.itemID,
                                            title: item.title,
                                            fields: item.fields,
                                            displayOrder: maxOrder))
            }
        }
        return saveAllItems(items)
    }

    func delete(itemID: String) -> Bool {
        return delete(itemIDs: [itemID])
    }

    /// 複数アイテムをまとめて削除する（Keychain への書き込みは 1 回で行う）
    func delete(itemIDs: [String]) -> Bool {
        var items = loadAllItems()
        items.removeAll { itemIDs.contains($0.itemID) }
        return saveAllItems(items)
    }

    func reorderItems(_ orderedItems: [SecureMenuItem]) -> Bool {
        let reordered = orderedItems.enumerated().map { index, item in
            SecureMenuItem(itemID: item.itemID, title: item.title, fields: item.fields, displayOrder: index)
        }
        return saveAllItems(reordered)
    }

    /// 全アイテムを削除する（テストのクリーンアップ用）。
    /// 指紋パスワードも未登録ならエントリごと削除し、旧形式のエントリ残骸も掃除する
    @discardableResult
    func deleteAllItems() -> Bool {
        _ = removeEntry(account: Self.legacyItemsKey)
        let (status, existing) = loadUserData()
        if status == errSecItemNotFound { return true }
        guard status == errSecSuccess else { return false }
        var userData = existing ?? SecureUserData()
        let hadItems = !(existing?.items.isEmpty ?? true)
        userData.items = []
        let removed = (userData.cryptoPassword ?? "").isEmpty
            ? removeEntry(account: Self.userDataKey)
            : writeUserData(userData)
        // 消すものが無かった場合は「変更なし」として通知しない
        if removed && hadItems { postItemsDidChange() }
        return removed
    }

    // MARK: - Crypto Password (指紋パスワード)

    /// 暗号化・復号化の指紋パスワード（固定パスワード）を保存する。
    /// user-data エントリ（セキュアアイテムと同一）の cryptoPassword に格納される
    @discardableResult
    func saveCryptoPassword(_ password: String) -> Bool {
        let (status, existing) = loadUserData()
        guard status == errSecSuccess || status == errSecItemNotFound else { return false }
        var userData = existing ?? SecureUserData()
        userData.cryptoPassword = password
        return writeUserData(userData)
    }

    /// 保存済みの指紋パスワードを読み出す。未登録の場合は nil を返す。
    /// ACL 付きエントリの場合、authenticate() 済みのコンテキストが紐付いていないと
    /// OS が追加の認証を要求する
    func loadCryptoPassword() -> String? {
        return loadUserData().userData?.cryptoPassword
    }

    /// 指紋パスワードが登録済みか。認証の前に呼ばれるので、強化した保護がオンでも鍵を開かずに答える
    func hasCryptoPassword() -> Bool {
        if let vault = currentVault() { return vault.contents.hasCryptoPassword }
        let password = loadCryptoPassword() ?? ""
        return !password.isEmpty
    }

    /// 指紋パスワードを削除する（テストのクリーンアップ用）。
    /// アイテムも無ければエントリごと削除し、旧形式のエントリ残骸も掃除する
    @discardableResult
    func deleteCryptoPassword() -> Bool {
        _ = removeEntry(account: Self.legacyCryptoPasswordKey)
        let (status, existing) = loadUserData()
        if status == errSecItemNotFound { return true }
        guard status == errSecSuccess, var userData = existing else { return false }
        userData.cryptoPassword = nil
        if userData.items.isEmpty {
            return removeEntry(account: Self.userDataKey)
        }
        return writeUserData(userData)
    }

    // MARK: - Private Helpers

    /// フィールドごとの Val 変更履歴の最大保持件数（超過分は古いものから自動削除する）
    static let maxFieldHistoryCount = 10

    /// 同じ itemID の既存アイテムを上書きする際、各フィールドの Val が変更されていた場合に、
    /// 旧値を「置き換えられた日時」つきで変更履歴に追記する。
    /// フィールドの対応付けは fieldID（安定 ID）で行うため、Label を変更しても履歴は追従する。
    /// fieldID を持たない旧形式データから移行する場合のみ label で対応付ける。
    /// 履歴は渡されたフィールドのものを正とする（ポップアップからの削除を反映するため）。
    ///
    /// label で対応付けるのは、新しいフィールドのどれとも fieldID が一致しない旧フィールドだけにする。
    /// そうしないと、既存と同じ Label のフィールドを追加したときに、別のフィールドの旧値が履歴に入る
    private func mergeFieldHistories(oldItem: SecureMenuItem, newItem: SecureMenuItem) -> SecureMenuItem {
        var merged = newItem
        let newFieldIDs = Set(newItem.fields.map(\.fieldID))
        merged.fields = newItem.fields.map { field in
            let oldField = oldItem.fields.first { $0.fieldID == field.fieldID }
                ?? oldItem.fields.first { !newFieldIDs.contains($0.fieldID) && $0.label == field.label }
            guard let old = oldField else { return field }
            var history = field.history
            // 履歴を残す種別（plain / url）のみ旧値を追記する。
            // TOTP は secret が極めて機微なため、メモは長文が履歴表示を壊すため残さない
            if field.kind.retainsValueHistory, old.value != field.value && !old.value.isEmpty {
                history.append(SecureMenuItem.FieldHistoryEntry(value: old.value, replacedAt: Date()))
            }
            // 上限を超えた分は古いものから削除する
            history = Array(history.suffix(Self.maxFieldHistoryCount))
            return field.updating(history: history)
        }
        return merged
    }

    private func saveAllItems(_ items: [SecureMenuItem]) -> Bool {
        // 既存エントリを読み出せていない状態で保存すると、読めなかったデータを
        // 上書きして消去してしまうため保存を拒否する
        guard !isKeychainAccessDenied else {
            NSLog("[SecureMenuService] saveAllItems: rejected to prevent overwriting unreadable keychain data")
            return false
        }
        // cryptoPassword を保持したまま items だけ差し替える（read-modify-write）
        let (status, existing) = loadUserData()
        guard status == errSecSuccess || status == errSecItemNotFound else { return false }
        var userData = existing ?? SecureUserData()
        userData.items = items
        guard writeUserData(userData) else { return false }
        postItemsDidChange()
        return true
    }
}

// MARK: - Notifications

extension Notification.Name {
    /// セキュアアイテムが変更された（保存・削除・並べ替え）。
    /// 同じサービスを共有する複数のウィンドウが表示を同期するために使う。
    /// object は変更を行った `SecureMenuService`
    static let secureItemsDidChange = Notification.Name("io.github.boyaki-machine.Thoth.secureItemsDidChange")
}
