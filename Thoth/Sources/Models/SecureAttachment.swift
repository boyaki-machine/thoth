//
//  SecureAttachment.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Foundation

/// セキュアアイテムに付けたファイル 1 つ分の情報。本体は `SecureAttachmentStore` が暗号化して置く。
///
/// `Field`（`kind == .attachment`）の `value` に、目印を付けた JSON として入れる。ファイル名は `label`。
/// 新しいキーにしないのは、旧版で保存し直すと知らないキーが消え、本体を開けなくなるため
struct SecureAttachment: Codable, Equatable {

    static let valuePrefix = "thoth-attachment:1:"

    /// 保存先でのファイル名（拡張子の手前）。中身を差し替えると変わる
    let fileID: String
    /// 暗号化する前の大きさ（バイト）
    let size: Int
    /// 添付した、または差し替えた日時
    let updatedAt: Date
    var note: String
    /// 本体を開くパスワード。ふだんは全ファイルで同じだが、別の Mac から取り込んだものや、
    /// パスワードの変更が途中で止まったものも開けるように、1 つずつ控えておく
    var password: String

    init(fileID: String, size: Int, updatedAt: Date = Date(), note: String = "", password: String) {
        self.fileID = fileID
        self.size = size
        // JSON に書いて読み直しても同じ値になるように、秒でそろえる
        self.updatedAt = Date(timeIntervalSinceReferenceDate: updatedAt.timeIntervalSinceReferenceDate.rounded())
        self.note = note
        self.password = password
    }

    /// フィールドの値から読む。添付ファイルの値でなければ nil
    init?(value: String) {
        guard value.hasPrefix(Self.valuePrefix),
              let decoded = try? JSONDecoder().decode(Self.self, from: Data(value.dropFirst(Self.valuePrefix.count).utf8)),
              // 取り込んだファイルに書かれた名前で、保存先の外を指せないようにする
              UUID(uuidString: decoded.fileID) != nil else { return nil }
        self = decoded
    }

    /// フィールドに入れる値
    var value: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        // 文字列・数・日付だけなので失敗しない
        guard let data = try? encoder.encode(self), let json = String(bytes: data, encoding: .utf8) else { return "" }
        return Self.valuePrefix + json
    }
}

// MARK: - Field

extension SecureMenuItem.Field {

    /// 添付ファイルのフィールドを作る。旧版では伏せ字のテキストに見える
    init(fieldID: String = UUID().uuidString, fileName: String, attachment: SecureAttachment, createdAt: Date = Date()) {
        self.init(fieldID: fieldID, label: fileName, value: attachment.value, isPassword: true,
                  kind: .attachment, isHiddenInPicker: true, createdAt: createdAt)
    }

    var attachment: SecureAttachment? {
        return kind == .attachment ? SecureAttachment(value: value) : nil
    }

    /// 検索窓で絞り込みの対象にする文字列。対象にしないものは nil
    var searchableValue: String? {
        if kind == .attachment { return attachment?.note }
        return isValueSearchable ? value : nil
    }
}

// MARK: - Item

extension SecureMenuItem {

    /// 添付ファイル以外のフィールド。画面では、こちらを上に並べる
    var regularFields: [Field] { fields.filter { $0.kind != .attachment } }
    var attachmentFields: [Field] { fields.filter { $0.kind == .attachment } }

    /// 添付ファイルを末尾に集めたもの。フィールドの位置を、画面の行の番号と一致させる
    var withAttachmentsLast: SecureMenuItem {
        var item = self
        item.fields = regularFields + attachmentFields
        return item
    }
}

extension Sequence where Element == SecureMenuItem {

    var attachments: [SecureAttachment] { flatMap { $0.attachmentFields.compactMap(\.attachment) } }
    var attachmentFileIDs: Set<String> { Set(attachments.map(\.fileID)) }
}
