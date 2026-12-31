//
//  RecoveryKey.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import CryptoKit
import Foundation

/// 強化した保護（SecureVault）を、この Mac の鍵が使えなくなったときに開くための回復キー。
///
/// 乱数 160 ビットを 32 文字で表し、打ち間違いを見つける 4 文字を後ろに付けて、4 文字ずつ区切る。
/// 使う文字は Crockford の Base32（見間違えやすい I・L・O・U を使わない）。
/// Thoth は回復キーを保存しない。表示したときに、利用者がパスワード管理アプリなどに控える。
struct RecoveryKey: Equatable {

    enum ParseError: Error, Equatable {
        /// 文字数が合わない（入力の途中を含む）
        case wrongLength
        /// 使わない文字があるか、検査用の文字と合わない
        case mistyped
    }

    private static let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
    private static let secretLength = 20
    private static let checkLength = 4
    private static let groupLength = 4
    /// 区切りを除いた文字数
    static let characterCount = 36

    let secret: Data

    /// 新しい回復キーを作る
    init() {
        // SymmetricKey は OS の暗号用の乱数で作られる
        secret = SymmetricKey(size: .init(bitCount: Self.secretLength * 8)).withUnsafeBytes { Data($0) }
    }

    /// 入力された文字列から読み取る。区切り・空白・大文字と小文字・全角と半角の違いは問わない
    init(parsing text: String) throws {
        let halfWidth = text.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? text
        let characters = halfWidth.uppercased().filter { $0.isLetter || $0.isNumber }.map { character -> Character in
            switch character {
            case "O": return "0"
            case "I", "L": return "1"
            default: return character
            }
        }
        guard characters.count == Self.characterCount else { throw ParseError.wrongLength }
        let body = Array(characters.dropLast(Self.checkLength))
        guard let decoded = Self.decode(body), Array(characters.suffix(Self.checkLength)) == Self.check(for: decoded) else {
            throw ParseError.mistyped
        }
        secret = decoded
    }

    /// 表示とコピーに使う文字列
    var text: String {
        let characters = Self.encode(secret) + Self.check(for: secret)
        return stride(from: 0, to: characters.count, by: Self.groupLength)
            .map { String(characters[$0..<min($0 + Self.groupLength, characters.count)]) }
            .joined(separator: "-")
    }

    // MARK: - Encoding

    private static func check(for secret: Data) -> [Character] {
        let digest = SHA256.hash(data: Data("Thoth recovery key check".utf8) + secret)
        return Array(encode(Data(digest)).prefix(checkLength))
    }

    /// 5 ビットずつ 1 文字にする。端数は 0 で埋める
    private static func encode(_ data: Data) -> [Character] {
        var characters = [Character](), buffer = 0, bits = 0
        for byte in data {
            buffer = (buffer << 8) | Int(byte)
            bits += 8
            while bits >= 5 {
                bits -= 5
                characters.append(alphabet[(buffer >> bits) & 31])
            }
            buffer &= (1 << bits) - 1
        }
        if bits > 0 { characters.append(alphabet[(buffer << (5 - bits)) & 31]) }
        return characters
    }

    private static func decode(_ characters: [Character]) -> Data? {
        var data = Data(), buffer = 0, bits = 0
        for character in characters {
            guard let value = alphabet.firstIndex(of: character) else { return nil }
            buffer = (buffer << 5) | value
            bits += 5
            if bits >= 8 {
                bits -= 8
                data.append(UInt8((buffer >> bits) & 255))
            }
            buffer &= (1 << bits) - 1
        }
        return data
    }
}
