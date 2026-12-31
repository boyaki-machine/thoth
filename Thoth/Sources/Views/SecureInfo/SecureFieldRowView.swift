//
//  SecureFieldRowView.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// セキュア情報確認ウィンドウの右ペインに並ぶ、フィールド 1 件分の行ビュー。
///
/// ```
/// [ ラベル ] [ 値 ..................... ] [👁] [↗] [⧉] [⋯]
/// ```
///
/// 種別ごとに値エリアとボタンの構成が変わる:
///
/// | 種別 | 値エリア | ボタン |
/// |---|---|---|
/// | plain | 単一行 | コピー |
/// | plain + マスク | 単一行（•••） | 表示切替 / コピー |
/// | totp | コード + 残り時間の棒（毎秒更新） | コピー（コードのみ） |
/// | url | 単一行 | 開く / コピー |
/// | note | 複数行 | コピー |
/// | secretNote | 複数行（•••） | 表示切替 / コピー |
///
/// たまにしか使わない操作（いつも伏せ字にする・変更履歴・並べ替え・削除）は
/// 末尾の ⋯ にまとめる。右クリックでも同じメニューが出る（+Menu.swift）。
///
/// **行ビューは使い捨て**にしている（NSTableView のようなセル再利用をしない）。
/// 再利用すると「表示中（👁 ON）の状態が別のフィールドの行に残る」事故が起きうるため。
final class SecureFieldRowView: NSView {

    /// レイアウト定数（組み立ては +Layout.swift）
    enum Layout {
        /// 「セキュアメニューに出さない」の印の幅
        static let hiddenMarkWidth: CGFloat = 18

        static let labelWidth: CGFloat    = 104
        static let spacing: CGFloat       = 12
        static let buttonSize: CGFloat    = 26
        static let buttonSpacing: CGFloat = 4
        /// 1 行の高さ。メモと、履歴を展開した行だけがこれより高くなる
        static let rowHeight: CGFloat     = 44
        /// 行の左端からラベルまで。並べ替えの掴み手 ≡ もこの中に収める
        static let leadingInset: CGFloat  = 18
        static let trailingInset: CGFloat = 8
        /// メモと履歴の上下の余白
        static let verticalInset: CGFloat = 10
        /// 並べ替えの掴み手 ≡ の幅
        static let handleWidth: CGFloat = 14
        static let handleLeading: CGFloat = 2
        /// ドラッグとみなす移動量。これ未満はクリックとして扱う
        static let dragThreshold: CGFloat = 3
        /// ドラッグ中に出す絵の余白
        static let dragImagePadding: CGFloat = 6
    }

    /// マスク表示に使う伏せ字
    static let maskedPlaceholder = "••••••••"

    /// 平文表示を自動で伏せ字へ戻すまでの秒数。
    /// 表示したまま離席すると画面に残り続けるため、時間で必ず閉じる
    static let revealTimeout: TimeInterval = 30

    /// この行のフィールド。**編集に追従させる**（`didEditLabel` / `didEditValue`）。
    /// 作ったときのまま持ち続けると、値を書き換えて伏せ字へ戻したあとの
    /// 表示とコピーが、書き換える前の値になってしまう
    private(set) var field: SecureMenuItem.Field
    /// パスワード等を一時的に平文表示しているか
    private(set) var isRevealed = false
    /// 平文表示を始めた時刻（自動解除の判定に使う）
    private(set) var revealedAt: Date?

    /// 読み取り専用モード（Keychain を読み出せない場合など）
    let isReadOnly: Bool

    /// コピー要求（TOTP はその時点のコードをコピーする）
    var onCopy: ((SecureFieldRowView) -> Void)?
    /// URL を開く要求
    var onOpenURL: ((SecureFieldRowView) -> Void)?
    /// ラベルが変更された（入力のたびに呼ばれる）
    var onLabelEdited: ((SecureFieldRowView, String) -> Void)?
    /// 値が変更された（入力のたびに呼ばれる）
    var onValueEdited: ((SecureFieldRowView, String) -> Void)?
    /// 編集が終わった（フォーカスが外れた）。保存のきっかけに使う
    var onEditingEnded: ((SecureFieldRowView) -> Void)?
    /// 「いつも伏せ字にする」が切り替えられた
    var onMaskToggled: ((SecureFieldRowView, Bool) -> Void)?
    /// 「セキュアメニューに出さない」が切り替えられた
    var onPickerVisibilityToggled: ((SecureFieldRowView, Bool) -> Void)?
    /// このフィールドの削除が要求された
    var onDelete: ((SecureFieldRowView) -> Void)?
    /// 平文表示が切り替えられた（自動解除タイマーの起動に使う）
    var onRevealToggled: ((SecureFieldRowView) -> Void)?
    /// 行を上下に動かす要求（⋯ メニュー。引数は移動量）
    var onMove: ((SecureFieldRowView, Int) -> Void)?
    /// 履歴の値のコピー要求
    var onCopyHistoryValue: ((SecureFieldRowView, SecureMenuItem.FieldHistoryEntry) -> Void)?
    /// 履歴の展開が切り替わった（行の高さが変わるので再レイアウトのきっかけに使う）
    var onHistoryToggled: ((SecureFieldRowView) -> Void)?
    /// 履歴の平文表示が切り替えられた（自動解除タイマーの起動に使う）
    var onHistoryRevealToggled: ((SecureFieldRowView) -> Void)?

    /// 履歴を展開中か。切り替えは +History.swift の `setHistoryExpanded(_:)` を通すこと
    var isHistoryExpanded = false
    var historyPanel: NSStackView?
    /// 行の高さの基準。折りたたみ時は値エリアの下端、展開時は履歴パネルの下端
    var collapsedBottomConstraint: NSLayoutConstraint?
    var expandedBottomConstraint: NSLayoutConstraint?
    /// 履歴パネルを差し込む基準になる値エリア（+History.swift から参照する）
    var valueContainerForHistory: NSView = NSView()

    /// マウスがこの行に乗っているか（掴み手 ≡ の表示条件）
    private(set) var isHovered = false
    private var hoverTrackingArea: NSTrackingArea?

    // 表示内容をユニットテストから検証できるよう internal にしている
    /// 並べ替えの掴み手 ≡。**ここからしかドラッグを始めない**。
    /// 行全体を掴めるようにすると、値欄のテキスト選択ドラッグと衝突する
    let dragHandle = NSImageView()
    let labelField = NSTextField(labelWithString: "")
    /// セキュアメニューに出さない設定だと分かる印
    let hiddenMark = NSImageView()
    let valueField = ConcealingTextField(labelWithString: "")
    let noteTextView = ConcealingTextView()
    let revealButton = NSButton()
    let openButton   = NSButton()
    let copyButton   = NSButton()
    /// たまにしか使わない操作のメニューを開くボタン ⋯（中身は +Menu.swift）
    let moreButton   = NSButton()
    /// 👁 で表示中に出す「あと何秒で伏せ字に戻るか」の説明
    let revealNoteLabel = NSTextField(labelWithString: "")
    /// ワンタイムパスワードの残り時間
    let totpProgressView = SecureTOTPProgressView()
    let totpRemainingLabel = NSTextField(labelWithString: "")
    /// 次の行との区切り線。最後の行では詳細ペインが隠す
    let separatorLine = NSBox()

    /// メモの打鍵の取り消し。伏せ字へ戻すときに、この行の分だけを捨てられるように分けて持つ
    let noteUndoManager = UndoManager()

    /// メモ用のスクロールビュー（組み立ては +Layout.swift）
    private(set) lazy var noteScrollView = NoteScrollView(fieldID: field.fieldID)

    // MARK: - Init

    init(field: SecureMenuItem.Field, isReadOnly: Bool = false) {
        self.field = field
        self.isReadOnly = isReadOnly
        super.init(frame: .zero)
        setupUI()
        updateValueDisplay()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - Display

    /// 値エリアに出す文字列を決める（純粋関数のためユニットテスト可能）。
    ///
    /// - TOTP は secret を決して画面に出さない。表示はその時点のコードだけなので
    ///   ここでは空を返し、`updateTOTPDisplay(code:remainingSeconds:)` が別に埋める
    /// - マスク指定のフィールドは、表示切替が ON のときだけ平文にする
    static func displayedValue(for field: SecureMenuItem.Field, isRevealed: Bool) -> String {
        guard field.kind.displaysRawValue else { return "" }
        // マスクを持たない種別では isPassword を無視する。旧データでメモに
        // マスク指定が残っていても、解除できない伏せ字にならないようにする
        guard field.kind.allowsPasswordToggle, field.isPassword, !isRevealed else { return field.value }
        return maskedPlaceholder
    }

    /// 表示切替を反転する。マスクを持たない種別では何もしない。
    /// - Parameter date: 平文表示を始めた時刻（自動解除の判定用。テストから注入する）
    func toggleReveal(at date: Date = Date()) {
        guard field.isPassword, field.kind.allowsPasswordToggle else { return }
        isRevealed.toggle()
        revealedAt = isRevealed ? date : nil
        updateValueDisplay()
        onRevealToggled?(self)
    }

    /// 平文表示を解除する（アイテムの切り替え・ウィンドウ非アクティブ化などで呼ぶ）。
    /// **展開中の履歴も一緒に伏せ字へ戻す。** 現在値だけ戻して過去の値が
    /// 平文のまま残ると、守っているつもりで守れていない状態になる
    func hideRevealedValue() {
        hideRevealedHistoryValues()
        guard isRevealed else { return }
        isRevealed = false
        revealedAt = nil
        updateValueDisplay()
    }

    /// 平文表示の期限が切れていれば伏せ字へ戻す。
    /// 表示したまま離席された場合に、画面に残り続けないようにするための保険
    /// - Returns: 実際に伏せ字へ戻した場合 true
    @discardableResult
    func hideRevealedValueIfExpired(now: Date = Date()) -> Bool {
        guard isRevealed, let revealedAt = revealedAt,
              now.timeIntervalSince(revealedAt) >= Self.revealTimeout else { return false }
        hideRevealedValue()
        return true
    }

    /// 値エリアを編集できるかを判定する（純粋関数のためユニットテスト可能）。
    ///
    /// - 読み取り専用モードでは編集不可
    /// - TOTP は secret を表示しないため編集不可（取り込み直しで置き換える）
    /// - **マスク中は編集不可**。伏せ字を表示したまま編集させると、
    ///   画面に見えている「••••••••」がそのまま値として保存されてしまう。
    ///   編集したい場合は 👁 で平文に切り替えてから行う
    static func isValueEditable(field: SecureMenuItem.Field, isRevealed: Bool, isReadOnly: Bool) -> Bool {
        guard !isReadOnly, field.kind.displaysRawValue else { return false }
        guard field.kind.allowsPasswordToggle, field.isPassword else { return true }
        return isRevealed
    }

    /// ラベルを編集できるか（読み取り専用でなければ種別を問わず編集できる）
    static func isLabelEditable(isReadOnly: Bool) -> Bool {
        return !isReadOnly
    }

    /// 値の欄を英字入力に限るか（純粋関数）。URL と、伏せ字にする値（パスワード）が対象
    static func takesRomanInputOnly(_ field: SecureMenuItem.Field) -> Bool {
        return field.kind == .url || (field.kind.allowsPasswordToggle && field.isPassword)
    }

    /// 値の欄に入力中なら終えさせる
    private func endValueEditing() {
        guard valueField.currentEditor() != nil || window?.firstResponder === noteTextView else { return }
        window?.makeFirstResponder(nil)
    }

    private func updateValueDisplay() {
        let editable = Self.isValueEditable(field: field, isRevealed: isRevealed, isReadOnly: isReadOnly)
        // 入力中のまま編集できるかどうかを切り替えると、macOS が英字入力の制限を解かず、
        // ほかの欄へ移っても日本語を打てなくなる。先に入力を終えさせる
        let wasEditable = field.kind.isMultiline ? noteTextView.isEditable : valueField.isEditable
        if wasEditable != editable { endValueEditing() }
        let displayed = Self.displayedValue(for: field, isRevealed: isRevealed)
        if field.kind.isMultiline {
            noteTextView.string = displayed
            noteScrollView.needsLayout = true
            noteTextView.isEditable = editable
            // 中身を入れ替えたあとに以前の打鍵を取り消すと、伏せ字に平文の断片が混ざる
            noteUndoManager.removeAllActions()
            if field.kind == .secretNote { noteTextView.font = Self.valueFont(for: field, isRevealed: isRevealed) }
        } else {
            valueField.stringValue = displayed
            valueField.isEditable = editable
            valueField.limitToRomanInput(editable && Self.takesRomanInputOnly(field))
            valueField.font = Self.valueFont(for: field, isRevealed: isRevealed)
            revealNoteLabel.isHidden = !isRevealed
        }
        revealButton.image = NSImage(systemSymbolName: isRevealed ? "eye.slash" : "eye",
                                     accessibilityDescription: L10n.secureInfoRevealValue)
        revealButton.contentTintColor = isRevealed ? .controlAccentColor : .secondaryLabelColor
    }

    /// 値の書体（純粋関数）。0 と O、1 と l を見分ける必要がある値は等幅にする
    static func valueFont(for field: SecureMenuItem.Field, isRevealed: Bool) -> NSFont {
        if field.isTOTP { return .monospacedSystemFont(ofSize: 18, weight: .semibold) }
        if isRevealed { return .monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular) }
        return .systemFont(ofSize: NSFont.systemFontSize)
    }

    /// TOTP 行の表示を更新する（1 秒ごとに呼ばれる）。
    /// コードを生成できない場合は `code` に nil を渡す
    func updateTOTPDisplay(code: String?, remainingSeconds: Int, period: Int = 0) {
        guard field.isTOTP else { return }
        valueField.stringValue = Self.totpDisplayString(code: code)
        let hasCode = code != nil
        totpProgressView.isHidden = !hasCode
        totpRemainingLabel.isHidden = !hasCode
        totpProgressView.fraction = Self.totpRemainingFraction(remainingSeconds: remainingSeconds, period: period)
        totpRemainingLabel.stringValue = L10n.totpRemainingFormat(remainingSeconds)
    }

    /// TOTP 行の表示文字列（純粋関数）。`123 456`
    static func totpDisplayString(code: String?) -> String {
        guard let code = code else { return "------" }
        return TOTPService.groupedCode(code)
    }

    /// 残り時間の棒の長さ（純粋関数）。0...1
    static func totpRemainingFraction(remainingSeconds: Int, period: Int) -> CGFloat {
        guard period > 0 else { return 0 }
        return min(max(CGFloat(remainingSeconds) / CGFloat(period), 0), 1)
    }

    // MARK: - Dragging

    /// 掴み手を押した位置。ドラッグ開始の判定に使う
    private var dragOrigin: NSPoint?

    /// 掴み手の上にあるクリックは自分で受け取る。
    /// `NSImageView` は `NSControl` の一員なので、素のままだと mouseDown を
    /// 自分で握ってしまい、ドラッグが始まらない
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isReadOnly, dragHandle.superview != nil else { return super.hitTest(point) }
        let local = convert(point, from: superview)
        return dragHandle.frame.contains(local) ? self : super.hitTest(point)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        // 掴み手以外から始まったクリックには関与しない（テキスト選択などを邪魔しない）
        guard !isReadOnly, dragHandle.superview != nil, dragHandle.frame.contains(point) else {
            super.mouseDown(with: event)
            return
        }
        dragOrigin = point
    }

    override func mouseDragged(with event: NSEvent) {
        guard let origin = dragOrigin else {
            super.mouseDragged(with: event)
            return
        }
        let point = convert(event.locationInWindow, from: nil)
        // わずかな手ぶれで並べ替えが始まらないよう、少し動かしてから開始する
        guard hypot(point.x - origin.x, point.y - origin.y) >= Layout.dragThreshold else { return }
        dragOrigin = nil
        beginFieldDrag(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        dragOrigin = nil
        super.mouseUp(with: event)
    }

    private func beginFieldDrag(with event: NSEvent) {
        beginDraggingSession(with: [makeDraggingItem()], event: event, source: self)
    }

    /// ドラッグ 1 件分を組み立てる。**外へ出す情報はここだけで決まる**ので、
    /// 中身をユニットテストから確認できるよう internal にしている。
    ///
    /// - ペイストボードに載せるのは **fieldID だけ**。値を載せると、
    ///   ドラッグ中のペイストボードを読める他のアプリへ機微情報が漏れる
    /// - 絵は行の写しではなく**ラベルだけ**（理由は `dragImage(label:)` を参照）
    func makeDraggingItem() -> NSDraggingItem {
        let pasteboardItem = NSPasteboardItem()
        pasteboardItem.setString(field.fieldID, forType: .thothSecureFieldRow)
        let draggingItem = NSDraggingItem(pasteboardWriter: pasteboardItem)
        let image = Self.dragImage(label: field.label)
        draggingItem.setDraggingFrame(NSRect(origin: .zero, size: image.size), contents: image)
        return draggingItem
    }

    /// ドラッグ中に出す絵。**行そのものの写しは使わない。**
    ///
    /// ドラッグの絵は行を離れてシステム側のウィンドウに描かれるため、
    /// このウィンドウに掛けた `NSWindow.sharingType = .none`（画面共有・収録からの除外）が
    /// 効かない。行を丸ごと写すと、👁 で表示中のパスワードやメモの本文が
    /// 画面収録に入りうる。**ラベルだけ**なら検索対象にも選択パネルにも出ている情報で、
    /// どのフィールドを掴んでいるかも分かる
    static func dragImage(label: String) -> NSImage {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.systemFontSize),
            .foregroundColor: NSColor.labelColor
        ]
        let text = label.isEmpty ? L10n.secureInfoMoveField : label
        let attributed = NSAttributedString(string: text, attributes: attributes)
        let textSize = attributed.size()
        let size = NSSize(width: max(textSize.width, 1) + Layout.dragImagePadding * 2,
                          height: max(textSize.height, 1) + Layout.dragImagePadding)
        let image = NSImage(size: size)
        image.lockFocus()
        attributed.draw(at: NSPoint(x: Layout.dragImagePadding, y: Layout.dragImagePadding / 2))
        image.unlockFocus()
        return image
    }

    // MARK: - Hover

    /// 掴み手はマウスが乗っているときだけ見せる。常に出すと行数ぶんの ≡ が並んで騒がしい
    private func updateHandleVisibility() {
        dragHandle.alphaValue = isHovered ? 1 : 0
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTrackingArea = hoverTrackingArea { removeTrackingArea(hoverTrackingArea) }
        guard !isReadOnly else { return }
        // .inVisibleRect にしておくと、スクロールや行の作り直しで矩形がずれない
        let area = NSTrackingArea(rect: .zero,
                                  options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        setHovered(true)
    }

    override func mouseExited(with event: NSEvent) {
        setHovered(false)
    }

    /// テストから hover 状態を再現するための入口を兼ねる（実イベントを合成せずに済ませる）
    func setHovered(_ hovered: Bool) {
        isHovered = hovered
        updateHandleVisibility()
    }

    // MARK: - Context menu

    /// 右クリックでも ⋯ と同じメニューを出す
    override func menu(for event: NSEvent) -> NSMenu? {
        return makeActionMenu()
    }
}

// MARK: - NSDraggingSource

extension SecureFieldRowView: NSDraggingSource {

    /// **アプリ内の並べ替えだけを許す。** 行を他のアプリへ引き出せると、
    /// ペイストボード経由で機微情報が渡る余地を作ってしまう
    func draggingSession(_ session: NSDraggingSession,
                         sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        return context == .withinApplication ? .move : []
    }
}

// MARK: - NSTextFieldDelegate / NSTextViewDelegate

extension SecureFieldRowView: NSTextFieldDelegate, NSTextViewDelegate {

    func controlTextDidChange(_ notification: Notification) {
        guard let control = notification.object as? NSTextField else { return }
        if control === labelField {
            didEditLabel(labelField.stringValue)
        } else if control === valueField {
            // マスク中は編集不可なので、ここへ来る値は必ず平文
            didEditValue(valueField.stringValue)
        }
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        onEditingEnded?(self)
    }

    func textDidChange(_ notification: Notification) {
        guard (notification.object as? NSTextView) === noteTextView else { return }
        // 伏せ字を値として書き戻さない
        guard Self.isValueEditable(field: field, isRevealed: isRevealed, isReadOnly: isReadOnly) else { return }
        noteScrollView.updateHeight()
        didEditValue(noteTextView.string)
    }

    func undoManager(for view: NSTextView) -> UndoManager? {
        return noteUndoManager
    }

    func textDidEndEditing(_ notification: Notification) {
        guard (notification.object as? NSTextView) === noteTextView else { return }
        onEditingEnded?(self)
    }

    private func didEditLabel(_ label: String) {
        field = field.updating(label: label)
        onLabelEdited?(self, label)
    }

    private func didEditValue(_ value: String) {
        field = field.updating(value: value)
        onValueEdited?(self, value)
    }
}
