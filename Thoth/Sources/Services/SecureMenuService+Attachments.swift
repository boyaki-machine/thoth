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

    /// 読み違えやすい文字を除いた 32 文字（約 187 ビット）
    static func makeAttachmentPassword() -> String {
        let characters = Array("ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789")
        // 既定の乱数は、暗号に使える強さを持つ（SystemRandomNumberGenerator）
        return String((0..<32).map { _ in characters[Int.random(in: characters.indices)] })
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
