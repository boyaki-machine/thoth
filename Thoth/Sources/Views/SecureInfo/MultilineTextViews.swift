//
//  MultilineTextViews.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// メモの本文を載せるスクロールビュー。中身の高さに合わせて伸び、下端の掴み手でも高さを変えられる
final class NoteScrollView: NSScrollView {

    static let minimumHeight: CGFloat = 84
    /// 自動で伸びる上限。これより長い本文は、掴み手で広げるかスクロールして読む
    static let maximumAutomaticHeight: CGFloat = 360
    static let maximumHeight: CGFloat = 1_200

    /// 掴み手で決めた高さ。行は表示のたびに作り直されるので、フィールドごとに覚えておく（ID と高さだけで、本文は持たない）
    private(set) static var manualHeights: [String: CGFloat] = [:]

    private let fieldID: String
    private lazy var heightConstraint = heightAnchor.constraint(equalToConstant: Self.minimumHeight)

    init(fieldID: String) {
        self.fieldID = fieldID
        super.init(frame: .zero)
        heightConstraint.isActive = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 表示する高さを決める（純粋関数）
    static func height(content: CGFloat, manual: CGFloat?) -> CGFloat {
        if let manual = manual { return min(max(manual, minimumHeight), maximumHeight) }
        return min(max(content.rounded(.up), minimumHeight), maximumAutomaticHeight)
    }

    var currentHeight: CGFloat { heightConstraint.constant }

    func updateHeight() {
        guard let textView = documentView as? NSTextView, let container = textView.textContainer,
              let layoutManager = textView.layoutManager else { return }
        layoutManager.ensureLayout(for: container)
        let content = layoutManager.usedRect(for: container).height + textView.textContainerInset.height * 2
        let height = Self.height(content: content, manual: Self.manualHeights[fieldID])
        if heightConstraint.constant != height { heightConstraint.constant = height }
    }

    /// 高さを手で決める。nil なら、中身に合わせて伸びる状態に戻す
    func setManualHeight(_ height: CGFloat?) {
        Self.manualHeights[fieldID] = height.map { Self.height(content: 0, manual: $0) }
        updateHeight()
    }

    override func layout() {
        super.layout()
        // 幅が変わると折り返しも変わる
        updateHeight()
    }

    /// 中身がすべて見えているときは、右ペイン全体をスクロールさせる
    override func scrollWheel(with event: NSEvent) {
        if let documentView = documentView, documentView.frame.height > contentView.bounds.height + 1 {
            super.scrollWheel(with: event)
        } else {
            nextResponder?.scrollWheel(with: event)
        }
    }
}

/// メモの下端の掴み手。上下にドラッグすると高さが変わり、ダブルクリックで自動に戻る
final class NoteResizeHandle: NSView {

    static let height: CGFloat = 10

    private weak var target: NoteScrollView?
    private var dragStart: (y: CGFloat, height: CGFloat)?

    init(target: NoteScrollView) {
        self.target = target
        super.init(frame: .zero)
        toolTip = L10n.secureInfoResizeNote
        setAccessibilityLabel(L10n.secureInfoResizeNote)
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: Self.height).isActive = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.tertiaryLabelColor.setFill()
        let grip = NSRect(x: bounds.midX - 16, y: bounds.midY - 1.5, width: 32, height: 3)
        NSBezierPath(roundedRect: grip, xRadius: 1.5, yRadius: 1.5).fill()
    }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .resizeUpDown) }

    override func mouseDown(with event: NSEvent) {
        guard let target = target else { return }
        if event.clickCount == 2 {
            target.setManualHeight(nil)
        } else {
            dragStart = (event.locationInWindow.y, target.currentHeight)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStart else { return }
        target?.setManualHeight(start.height + start.y - event.locationInWindow.y)
    }

    override func mouseUp(with event: NSEvent) { dragStart = nil }
}

/// 改行でき、行数に合わせて高さが伸びる入力欄
final class GrowingTextField: NSTextField {

    private var measuredWidth: CGFloat = 0

    override var stringValue: String {
        didSet { invalidateIntrinsicContentSize() }
    }

    override var intrinsicContentSize: NSSize {
        let text = currentEditor()?.string ?? stringValue
        // 末尾の改行の分も、次の行が見えるように高さを取る
        let measured = text.isEmpty || text.hasSuffix("\n") ? text + " " : text
        // 描くときと同じ計算で測る。低く見積もると、入り切らない最後の行が描かれない
        let measuringCell = NSTextFieldCell(textCell: measured)
        measuringCell.font = font
        measuringCell.wraps = true
        let width = bounds.width > 0 ? bounds.width : .greatestFiniteMagnitude
        let size = measuringCell.cellSize(forBounds: NSRect(x: 0, y: 0, width: width, height: .greatestFiniteMagnitude))
        return NSSize(width: NSView.noIntrinsicMetric, height: size.height.rounded(.up))
    }

    override func textDidChange(_ notification: Notification) {
        super.textDidChange(notification)
        invalidateIntrinsicContentSize()
    }

    override func layout() {
        super.layout()
        guard bounds.width != measuredWidth else { return }
        measuredWidth = bounds.width
        invalidateIntrinsicContentSize()
    }
}
