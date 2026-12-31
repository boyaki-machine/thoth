//
//  SecureMenuItem.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2018 Clipy Project.
//

import Foundation

// MARK: - SecureMenuItem

struct SecureMenuItem: Codable, Equatable {
    let itemID: String
    var title: String
    var fields: [Field]
    var displayOrder: Int

    init(itemID: String = UUID().uuidString, title: String, fields: [Field] = [], displayOrder: Int = 0) {
        self.itemID = itemID
        self.title = title
        self.fields = fields
        self.displayOrder = displayOrder
    }

    /// 過去の Val 値と、その値が別の値に置き換えられた日時
    struct FieldHistoryEntry: Codable, Equatable {
        let value: String
        let replacedAt: Date
    }

    struct Field: Codable, Equatable {

        // Kind・ValueSearchability・CodingKeys は型の入れ子が 2 段（SecureMenuItem.Field.Xxx）になるが、
        // 意図的に外に出さない。Field の保存形式（JSON）と一体の型で、外に出すとアプリ全体の参照を
        // 書き換えることになる。セキュアアイテム（特に TOTP）を失わせない約束のため、触る範囲を最小にする
        /// フィールドの種別。
        ///
        /// - `.plain`: 通常のテキスト（ID・パスワードなど）
        /// - `.totp`: `value` に TOTP secret（`otpauth://` URI または Base32 secret）を保持し、
        ///   選択時にその時点のワンタイムコードを計算して出力する
        /// - `.url`: ログイン先などの URL。ブラウザで開ける
        /// - `.note`: 契約番号・連絡先といった複数行のメモ
        /// - `.secretNote`: SSH の秘密鍵や回復コードのような、伏せ字にする複数行の値
        /// - `.attachment`: 添付ファイル。`value` に `SecureAttachment` を保持する
        ///
        /// 種別ごとの振る舞いは Bool の直判定ではなく、下部の capability
        /// （`retainsValueHistory` など）を通して分岐すること。capability は
        /// `default` の無い switch で定義してあるため、種別を追加すると
        /// 判断が必要な箇所がすべてコンパイルエラーとして表面化する。
        enum Kind: String, Codable { // swiftlint:disable:this nesting
            case plain
            case totp
            case url
            case note
            case secretNote
            case attachment
        }

        /// 検索窓の絞り込みで値を対象にする条件（種別ごとの割り当ては `Kind.valueSearchability`）
        enum ValueSearchability { // swiftlint:disable:this nesting
            /// マスク指定に関わらず対象にする
            case always
            /// マスク（`isPassword`）が掛かっていないときだけ対象にする
            case unlessMasked
            /// 対象にしない
            case never
        }

        /// フィールドの安定 ID。Label を変更しても Val の変更履歴が追従できるようにするためのもの
        let fieldID: String
        let label: String
        let value: String
        let isPassword: Bool
        /// フィールド種別（旧データには存在しないため decode 時は `.plain` にフォールバック）
        let kind: Kind
        /// セキュア選択パネルに出さないか。参照するだけの情報（会員番号の控え、取り込んだタグなど）を、
        /// 貼り付けの候補に混ぜないためのもの。確認ウィンドウには常に出し、検索の対象にも含める
        let isHiddenInPicker: Bool
        /// Val の変更履歴（新しい値に置き換えられた旧値のリスト）。
        /// 履歴の追記・上限管理は `SecureMenuService.save(_:)` が保存時に自動で行う。
        let history: [FieldHistoryEntry]
        /// フィールド作成日時。TOTP フィールドの場合、編集画面で作成日時をプレースホルダーに表示する。
        let createdAt: Date

        var isTOTP: Bool { kind == .totp }

        /// セキュア選択パネルに出すか（種別ごとの規則と、フィールドごとの設定の両方で決まる）
        var isVisibleInPicker: Bool { kind.isVisibleInPicker && !isHiddenInPicker }

        /// 検索窓（確認ウィンドウ・選択パネル共通）で、このフィールドの値を
        /// 絞り込みの対象にしてよいか。
        /// 種別ごとの規則（`Kind.valueSearchability`）とマスク指定の組み合わせで決まる
        var isValueSearchable: Bool {
            switch kind.valueSearchability {
            case .always: return true
            case .unlessMasked: return !isPassword
            case .never: return false
            }
        }

        init(fieldID: String = UUID().uuidString, label: String, value: String,
             isPassword: Bool = false, kind: Kind = .plain, isHiddenInPicker: Bool = false,
             history: [FieldHistoryEntry] = [], createdAt: Date = Date()) {
            self.fieldID = fieldID
            self.label = label
            self.value = value
            self.isPassword = isPassword
            self.kind = kind
            self.isHiddenInPicker = isHiddenInPicker
            self.history = history
            self.createdAt = createdAt
        }

        /// 指定したプロパティだけを差し替えた新しい Field を返す（copy-with）。
        ///
        /// `Field` は全プロパティが `let` のため、編集のたびに作り直す必要がある。
        /// このときイニシャライザを直接呼ぶと、引数を省略したプロパティが既定値へ
        /// 黙って初期化される。特に `fieldID` は値変更履歴の対応付けを、
        /// `createdAt` は TOTP の登録日時表示を壊すため、
        /// **既存フィールドの差分更新は必ずこのメソッドを通すこと**。
        ///
        /// `fieldID` と `createdAt` はフィールドの同一性・生成時刻を表すため変更できない。
        func updating(label: String? = nil,
                      value: String? = nil,
                      isPassword: Bool? = nil,
                      kind: Kind? = nil,
                      isHiddenInPicker: Bool? = nil,
                      history: [FieldHistoryEntry]? = nil) -> Field {
            return Field(fieldID: fieldID,
                         label: label ?? self.label,
                         value: value ?? self.value,
                         isPassword: isPassword ?? self.isPassword,
                         kind: kind ?? self.kind,
                         isHiddenInPicker: isHiddenInPicker ?? self.isHiddenInPicker,
                         history: history ?? self.history,
                         createdAt: createdAt)
        }

        /// 同じフィールドの、別に持っていた変更履歴を加える。旧値が同じものは重ねない
        func mergingHistory(of other: Field) -> Field {
            let known = Set(history.map(\.value))
            return updating(history: (history + other.history.filter { !known.contains($0.value) })
                .sorted { $0.replacedAt < $1.replacedAt })
        }

        // 保存形式（JSON のキー）。Field の中に置く必要がある（Kind と同じ理由で入れ子を許す）
        private enum CodingKeys: String, CodingKey { // swiftlint:disable:this nesting
            case fieldID, label, value, isPassword, kind, history, createdAt
            /// v1.2.0 で追加した拡張種別（`url` / `note` など）の保存先。
            /// 旧バージョンは知らないキーとして黙って無視するため、
            /// ダウングレードしてもデータが壊れない（`encode(to:)` の注記を参照）
            case contentKind
            /// 旧バージョンは黙って無視する。読んだフィールドは選択パネルに出るだけで、値は変わらない
            case isHiddenInPicker
        }

        /// 旧形式（`fieldID` / `kind` / `history` / `createdAt` キーなし）の保存データ・エクスポートファイルも読めるようにする
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            fieldID = try container.decodeIfPresent(String.self, forKey: .fieldID) ?? UUID().uuidString
            label = try container.decode(String.self, forKey: .label)
            let rawValue = try container.decode(String.self, forKey: .value)
            isPassword = try container.decode(Bool.self, forKey: .isPassword)
            // 種別は enum ではなく String として読む。enum で直接デコードすると
            // 未知の raw 値（将来の版が書いた種別）で decodeIfPresent が throw し、
            // ユーザーデータ全体が読めなくなる。読めないデータは
            // SecureMenuService が保存を拒否するため、アプリが編集不能に陥る
            let rawKind = try container.decodeIfPresent(String.self, forKey: .kind)
            let rawContentKind = try container.decodeIfPresent(String.self, forKey: .contentKind)
            let decodedKind = rawContentKind.flatMap(Kind.init(rawValue:))
                ?? rawKind.flatMap(Kind.init(rawValue:))
                ?? .plain
            // 旧版で保存し直すと contentKind が消える。添付ファイルは値の形で見分けられるので、元に戻す
            let attachment = SecureAttachment(value: rawValue)
            kind = decodedKind == .plain && attachment != nil ? .attachment : decodedKind
            // 保存した内容を読み直して比べるので、書き方の違い（キーの順など）をここでそろえる
            value = kind == .attachment ? attachment?.value ?? rawValue : rawValue
            isHiddenInPicker = try container.decodeIfPresent(Bool.self, forKey: .isHiddenInPicker) ?? false
            history = try container.decodeIfPresent([FieldHistoryEntry].self, forKey: .history) ?? []
            createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        }

        /// 拡張種別を `kind` ではなく `contentKind` に書き分ける。
        ///
        /// `kind` には旧バージョンが解釈できる値（`plain` / `totp`）だけを書く。
        /// ここに `url` / `note` を書いてしまうと、v1.1.x 以前の
        /// `decodeIfPresent(Kind.self, forKey: .kind)` が throw してユーザーデータ全体が
        /// 読めなくなる。旧バージョンから見ると拡張種別のフィールドは「ただのテキスト」
        /// として扱われ、値は無傷のまま残る（TOTP secret も同様）。
        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(fieldID, forKey: .fieldID)
            try container.encode(label, forKey: .label)
            try container.encode(value, forKey: .value)
            try container.encode(isPassword, forKey: .isPassword)
            try container.encode(kind.legacyCompatibleKind, forKey: .kind)
            if kind != kind.legacyCompatibleKind {
                try container.encode(kind, forKey: .contentKind)
            }
            if isHiddenInPicker {
                try container.encode(isHiddenInPicker, forKey: .isHiddenInPicker)
            }
            try container.encode(history, forKey: .history)
            try container.encode(createdAt, forKey: .createdAt)
        }
    }
}

// MARK: - Field Kind Capabilities

/// 種別ごとの振る舞いをここに集約する。呼び出し側で `kind == .totp` のような
/// 直判定を書くと、種別が増えたときに修正漏れが静かに発生する。
/// すべて `default` の無い switch で書いてあるため、`Kind` に case を追加すると
/// 判断が必要な箇所がコンパイルエラーとして列挙される。
extension SecureMenuItem.Field.Kind {

    /// 値が置き換えられたときに旧値を変更履歴として残すか。
    /// TOTP は secret が極めて機微なため、メモは長文が履歴メニューの 1 行表示を
    /// 壊し上限 10 件を推敲で使い切ってしまうため、いずれも残さない
    var retainsValueHistory: Bool {
        switch self {
        case .plain, .url: return true
        case .totp, .note, .secretNote, .attachment: return false
        }
    }

    /// 単一行のテキストフィールドで値を直接編集できるか。
    /// false の種別は、テーブルのセルから値を読み取ってはならない
    /// （TOTP は secret を表示しないため、メモは改行が失われるため、
    /// いずれもセルの内容が実際の値と一致しない）
    var allowsSingleLineEditing: Bool {
        switch self {
        case .plain, .url: return true
        case .totp, .note, .secretNote, .attachment: return false
        }
    }

    /// マスク表示（🔒）の切り替えを許すか。
    /// メモは長文の覚書で、伏せ字にすると内容を確認できず用を成さないため対象外。
    /// TOTP は secret を表示しないため、そもそもマスクの概念が無い
    var allowsPasswordToggle: Bool {
        switch self {
        case .plain, .url, .secretNote: return true
        case .totp, .note, .attachment: return false
        }
    }

    /// セキュア選択パネル（幅 260px・1 行 22px）に表示するか。
    /// メモは長文でこのパネルに収まらないため、確認ウィンドウ専用にする
    var isVisibleInPicker: Bool {
        switch self {
        case .plain, .totp, .url, .secretNote: return true
        case .note, .attachment: return false
        }
    }

    /// 検索窓で、ラベルだけでなく値（`value`）も絞り込みの対象にするか。
    /// 条件は確認ウィンドウと選択パネルで共通（`SecureItemSearch`）。
    ///
    /// - `.unlessMasked`: マスク（🔒）が掛かっていなければ対象にする。
    ///   URL やユーザー ID は「どのアカウントだったか」を値の断片から探す用途があるため
    /// - `.always`: マスクの状態に関わらず対象。メモはマスクの概念を持たない種別だが、
    ///   旧データや取り込んだ JSON で `isPassword` が立っていることがある
    /// - `.never`: 対象にしない。TOTP secret は値の断片で探す用途が無いうえ、
    ///   秘密情報を検索窓へ打たせる動機を作らないため
    var valueSearchability: SecureMenuItem.Field.ValueSearchability {
        switch self {
        case .plain, .url, .secretNote: return .unlessMasked
        case .note: return .always
        // 添付ファイルはメモだけを探せる（`Field.searchableValue`）
        case .totp, .attachment: return .never
        }
    }

    /// 値が複数行になりうるか（確認ウィンドウで NSTextView を使うか）
    var isMultiline: Bool {
        switch self {
        case .note, .secretNote: return true
        case .plain, .totp, .url, .attachment: return false
        }
    }

    /// 保存されている値をそのまま画面に表示してよいか。
    /// TOTP は secret ではなくその時点のワンタイムコードだけを表示する
    var displaysRawValue: Bool {
        switch self {
        case .plain, .url, .note, .secretNote: return true
        case .totp, .attachment: return false
        }
    }

    /// v1.1.x 以前が解釈できる種別への写像（保存形式の後方互換に使う）。
    /// 拡張種別は旧バージョンから見ると「ただのテキスト」になる
    var legacyCompatibleKind: SecureMenuItem.Field.Kind {
        switch self {
        case .plain, .url, .note, .secretNote, .attachment: return .plain
        case .totp: return .totp
        }
    }
}

// MARK: - Picker Fields

extension SecureMenuItem {

    /// セキュア選択パネルのサブパネルに表示するフィールド。
    ///
    /// 選択確定時の `fieldIndex` はこの配列に対する添字として記録・復元されるため、
    /// 表示と確定の両方で必ずこのプロパティを通すこと（`item.fields` を直接使うと
    /// 継続ペーストモードの復元位置がずれる）
    var pickerFields: [Field] {
        return fields.filter { $0.isVisibleInPicker }
    }
}

// MARK: - SecureFieldSelection

final class SecureFieldSelection: NSObject {
    let parentItemID: String
    /// 通常フィールドはペーストする文字列。TOTP フィールドの場合は secret（`value`）を保持し、
    /// 出力時に TOTPService でその時点のコードを計算する。
    let fieldValue: String
    let fieldIndex: Int
    let kind: SecureMenuItem.Field.Kind

    var isTOTP: Bool { kind == .totp }

    init(parentItemID: String, fieldValue: String, fieldIndex: Int,
         kind: SecureMenuItem.Field.Kind = .plain) {
        self.parentItemID = parentItemID
        self.fieldValue = fieldValue
        self.fieldIndex = fieldIndex
        self.kind = kind
    }
}

// MARK: - SecureSelectionContext

final class SecureSelectionContext {
    private(set) var lastParentItemID: String?
    private(set) var lastFieldIndex: Int?
    private(set) var lastSelectedDate: Date?

    static let recencyWindow: TimeInterval = 30

    var isWithinWindow: Bool {
        guard let date = lastSelectedDate else { return false }
        return Date().timeIntervalSince(date) < SecureSelectionContext.recencyWindow
    }

    func record(parentItemID: String, fieldIndex: Int) {
        lastParentItemID = parentItemID
        lastFieldIndex = fieldIndex
        lastSelectedDate = Date()
    }

    func clear() {
        lastParentItemID = nil
        lastFieldIndex = nil
        lastSelectedDate = nil
    }
}
