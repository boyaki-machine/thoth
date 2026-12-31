//
//  SecureMenuService+Attachments.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Foundation

/// 添付ファイルに共通のパスワード
extension SecureMenuService {

    /// 今のパスワード。まだ無ければ nil
    func attachmentPassword() -> String? {
        return loadUserData().userData?.currentAttachmentPassword
    }

    /// 今のパスワード。まだ無ければ作って保存する。読み書きできなければ nil
    func ensureAttachmentPassword() -> String? {
        let (status, loaded) = loadUserData()
        guard status == errSecSuccess || status == errSecItemNotFound else { return nil }
        var userData = loaded ?? SecureUserData()
        if let password = userData.currentAttachmentPassword { return password }
        let password = Self.makeAttachmentPassword()
        userData.attachmentPassword = password
        return writeUserData(userData) && attachmentPassword() == password ? password : nil
    }

    /// パスワードと、暗号化し直した後のアイテムを 1 回で保存し、読み直して確かめる
    func save(_ items: [SecureMenuItem], attachmentPassword password: String) -> Bool {
        let (status, loaded) = loadUserData()
        guard status == errSecSuccess || status == errSecItemNotFound else { return false }
        var userData = loaded ?? SecureUserData()
        userData.items = items
        userData.attachmentPassword = password
        guard writeUserData(userData), let saved = loadUserData().userData,
              saved.items == items, saved.attachmentPassword == password else { return false }
        postItemsDidChange()
        return true
    }

    // MARK: - Strength

    /// 自動で作るパスワードの長さ。90 種類の文字から選ぶと約 260 ビットになり、
    /// AES-256 の鍵（256 ビット）を総当たりするより破りにくくなる
    static let attachmentPasswordLength = 40
    /// 自分で決めるときの最低の長さ
    static let minimumAttachmentPasswordLength = 20

    /// パスワードに使う文字。4 種類すべてを必ず含める。
    /// シェルで openssl に渡すときに書き間違えやすい引用符・バックスラッシュ・バッククォートは使わない
    static let attachmentPasswordCharacters = [
        "ABCDEFGHIJKLMNOPQRSTUVWXYZ", "abcdefghijklmnopqrstuvwxyz", "0123456789", "!#$%&()*+,-./:;<=>?@[]^_{|}~"
    ]

    static func makeAttachmentPassword() -> String {
        let characters = Array(attachmentPasswordCharacters.joined())
        while true {
            // 既定の乱数は、暗号に使える強さを持つ（SystemRandomNumberGenerator）。
            // 種類が欠けたら全体を作り直す。足りない文字を後から差し込むと、並びが偏るため
            let password = String((0..<attachmentPasswordLength).map { _ in characters[Int.random(in: characters.indices)] })
            if containsAllKinds(password) { return password }
        }
    }

    /// 大文字・小文字・数字・記号をすべて含むか（純粋関数）
    static func containsAllKinds(_ password: String) -> Bool {
        let scalars = password.unicodeScalars
        let alphanumerics = CharacterSet(charactersIn: attachmentPasswordCharacters[0...2].joined())
        return attachmentPasswordCharacters[0...2].allSatisfy { kind in scalars.contains { kind.unicodeScalars.contains($0) } }
            && scalars.contains { !alphanumerics.contains($0) && !CharacterSet.whitespaces.contains($0) }
    }
}

extension SecureUserData {

    /// 旧版で保存し直すと `attachmentPassword` は消える。そのときは添付ファイルの控えから、最も多いものを使う
    var currentAttachmentPassword: String? {
        if let password = attachmentPassword, !password.isEmpty { return password }
        let counts = Dictionary(grouping: items.attachments.map(\.password), by: { $0 }).mapValues(\.count)
        return counts.max { ($0.value, $0.key) < ($1.value, $1.key) }?.key
    }
}
