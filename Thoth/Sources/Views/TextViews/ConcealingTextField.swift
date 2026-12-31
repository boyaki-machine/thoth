//
//  ConcealingTextField.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// 選択した範囲のコピーを、秘匿値として扱えるテキストビュー。
///
/// 標準のコピー（⌘C・右クリックのメニュー）は秘匿マーカーを付けないので、パスワードを選んでコピーすると
/// 履歴に平文で残る。コピーのボタンと同じように、履歴に残さず、一定時間後に消す
final class ConcealingTextView: NSTextView {

    var concealsCopy = false

    override func copy(_ sender: Any?) {
        guard concealsCopy else { return super.copy(sender) }
        let range = selectedRange()
        guard range.length > 0 else { return }
        let pasteService = AppEnvironment.current.pasteService
        pasteService.copyConcealedToPasteboard(with: (string as NSString).substring(with: range))
        pasteService.scheduleConcealedClear()
    }

    override func cut(_ sender: Any?) {
        guard concealsCopy else { return super.cut(sender) }
        guard isEditable else { return }
        copy(sender)
        delete(sender)
    }
}

/// 選択した範囲のコピーを、秘匿値として扱えるテキストフィールド
final class ConcealingTextField: NSTextField {

    override static var cellClass: AnyClass? {
        get { ConcealingTextFieldCell.self }
        set {}
    }

    var concealsCopy: Bool {
        get { (cell as? ConcealingTextFieldCell)?.concealsCopy ?? false }
        set { (cell as? ConcealingTextFieldCell)?.concealsCopy = newValue }
    }
}

private final class ConcealingTextFieldCell: NSTextFieldCell {

    var concealsCopy = false
    /// 編集や選択の間だけ使われるテキストビュー。標準のものはウィンドウ共有なので、差し替えずに別に持つ
    private lazy var concealingEditor: ConcealingTextView = {
        let editor = ConcealingTextView()
        editor.isFieldEditor = true
        editor.allowsUndo = true
        editor.concealsCopy = true
        return editor
    }()

    override func fieldEditor(for controlView: NSView) -> NSTextView? {
        return concealsCopy ? concealingEditor : super.fieldEditor(for: controlView)
    }
}
