//
//  DialogParts.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

// 暗号化・パスワード生成・指紋パスワードなど、入力して実行する画面で使う共通の部品

// MARK: - Primary Button

/// 画面の主ボタン。1 画面に 1 つだけ置き、キーを常に添えて見せる。
///
/// 地の色は自分で描く。標準の `bezelColor` は、ウィンドウが非アクティブになると灰色に変わり、
/// 白い文字が読めなくなるため
final class PrimaryActionButton: NSButton {

    private enum Layout {
        static let minWidth: CGFloat = 128
        static let height: CGFloat = 30
        static let sidePadding: CGFloat = 14
        static let cornerRadius: CGFloat = 6
    }

    private(set) var actionTitle = ""
    private var key = ""

    // Tab での移動先に含めるため、「フルキーボードアクセス」がオフでもフォーカスを受け取る
    override var acceptsFirstResponder: Bool { true }

    override var intrinsicContentSize: NSSize {
        return NSSize(width: max(Layout.minWidth, ceil(text.size().width) + Layout.sidePadding * 2), height: Layout.height)
    }

    init() {
        super.init(frame: .zero)
        isBordered = false
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(title: String, key: String) {
        actionTitle = title
        self.key = key
        setAccessibilityLabel(title)
        invalidateIntrinsicContentSize()
        needsDisplay = true
    }

    /// `⏎` のボタンは、⌘ を押したまま ⏎ を押しても効く（⌘ を押すと、ほかのボタンのキーが出るため）
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if keyEquivalent == "\r", isEnabled, !isHiddenOrHasHiddenAncestor, event.type == .keyDown,
           ShortcutHintController.commandedKey(keyCode: event.keyCode, modifiers: event.modifierFlags) == "⏎" {
            performClick(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    private var text: NSAttributedString {
        let color: NSColor = isEnabled ? .alternateSelectedControlTextColor : .disabledControlTextColor
        let text = NSMutableAttributedString(string: actionTitle, attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .semibold), .foregroundColor: color
        ])
        text.append(NSAttributedString(string: "   \(key)", attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize), .foregroundColor: color
        ]))
        return text
    }

    private var shape: NSBezierPath {
        return NSBezierPath(roundedRect: bounds, xRadius: Layout.cornerRadius, yRadius: Layout.cornerRadius)
    }

    override func draw(_ dirtyRect: NSRect) {
        let base: NSColor = isEnabled ? .controlAccentColor : .quaternaryLabelColor
        (isHighlighted ? base.withSystemEffect(.pressed) : base).setFill()
        shape.fill()
        let size = text.size()
        text.draw(at: CGPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2))
    }

    override var focusRingMaskBounds: NSRect { bounds }

    override func drawFocusRingMask() {
        shape.fill()
    }
}

// MARK: - Framed View

/// 角丸の枠。中身は `contentView` に置く
class FramedView: NSView {

    private enum Layout {
        static let cornerRadius: CGFloat = 9
        static let dash: [CGFloat] = [4, 3]
    }

    let contentView = NSView()
    private let isDashed: Bool
    /// ドラッグ中のファイルを受け取れることを示す強調
    var isHighlighted = false {
        didSet { needsDisplay = true }
    }

    init(isDashed: Bool = false, insets: NSEdgeInsets = NSEdgeInsets(top: 12, left: 14, bottom: 12, right: 14)) {
        self.isDashed = isDashed
        super.init(frame: .zero)
        contentView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(contentView)
        NSLayoutConstraint.activate([
            contentView.topAnchor.constraint(equalTo: topAnchor, constant: insets.top),
            contentView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -insets.bottom),
            contentView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: insets.left),
            contentView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -insets.right)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 中身を枠いっぱいに置く
    func embed(_ view: NSView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: contentView.topAnchor),
            view.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            view.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: contentView.trailingAnchor)
        ])
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1),
                                xRadius: Layout.cornerRadius, yRadius: Layout.cornerRadius)
        (isHighlighted ? NSColor.controlAccentColor.withAlphaComponent(0.12) : .controlBackgroundColor).setFill()
        path.fill()
        if isDashed {
            path.setLineDash(Layout.dash, count: Layout.dash.count, phase: 0)
            path.lineWidth = 1.5
        }
        let line: NSColor = isDashed ? .tertiaryLabelColor : .separatorColor
        (isHighlighted ? NSColor.controlAccentColor : line).setStroke()
        path.stroke()
    }
}

// MARK: - Layout Helpers

enum DialogLayout {

    static let margin: CGFloat = 20
    static let spacing: CGFloat = 16
    static let labelWidth: CGFloat = 92

    static func row(_ views: [NSView], spacing: CGFloat = 8) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.spacing = spacing
        return stack
    }

    static func column(_ views: [NSView], spacing: CGFloat) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = spacing
        for view in views {
            view.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor).isActive = true
        }
        return stack
    }

    /// 項目名と入力欄を並べた 1 行。項目名の幅をそろえて、入力欄の左端を縦に通す
    static func labeledRow(_ title: String, _ views: [NSView], labelWidth: CGFloat = Self.labelWidth) -> NSStackView {
        let label = NSTextField(labelWithString: title)
        label.lineBreakMode = .byTruncatingTail
        label.widthAnchor.constraint(equalToConstant: labelWidth).isActive = true
        views.forEach { $0.setAccessibilityLabel($0.accessibilityLabel() ?? title) }
        return row([label] + views)
    }

    /// 幅の余りを引き受ける空白
    static func spacer() -> NSView {
        let view = NSView()
        view.setContentHuggingPriority(.init(1), for: .horizontal)
        view.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        return view
    }

    static func separator() -> NSBox {
        let line = NSBox()
        line.boxType = .separator
        return line
    }

    /// 区切り線の下にボタンを並べた、画面の一番下の行
    static func footer(_ views: [NSView]) -> NSView {
        let line = separator()
        let buttons = row(views)
        let stack = column([line, buttons], spacing: 14)
        NSLayoutConstraint.activate([line, buttons].map { $0.widthAnchor.constraint(equalTo: stack.widthAnchor) })
        return stack
    }

    static func note(_ text: String = "") -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.isSelectable = false
        label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        label.textColor = .secondaryLabelColor
        return label
    }

    /// 区切りを縦に並べて画面いっぱいに置く。隠した区切りの分は詰まる
    static func fill(_ view: NSView, with sections: [NSView], width: CGFloat) {
        let stack = NSStackView(views: sections)
        stack.orientation = .vertical
        stack.spacing = spacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            view.widthAnchor.constraint(equalToConstant: width),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: margin),
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -margin),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: margin),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -margin)
        ] + sections.map { $0.widthAnchor.constraint(equalTo: stack.widthAnchor) })
    }
}

extension NSTextField {

    /// 半角の英数字と記号しか入れない欄にする。フォーカスがある間だけ日本語入力などが英字入力に替わり、
    /// 離れると元に戻る（伏せ字の欄 `NSSecureTextField` は、もとからこう動く）。
    /// 日本語を打てなくなるので、日本語を入れうる欄には使わない。貼り付けは妨げない
    func limitToRomanInput(_ isLimited: Bool = true) {
        let cell = self.cell as? NSTextFieldCell
        cell?.allowedInputSourceLocales = isLimited ? [NSAllRomanInputSourcesLocaleIdentifier] : nil
    }
}

extension NSViewController {

    /// 区切りの出し入れのあと、ウィンドウの高さを中身に合わせる。上端は動かさない
    func resizeWindowToFitContent() {
        guard let window = view.window else { return }
        view.layoutSubtreeIfNeeded()
        let size = window.frameRect(forContentRect: CGRect(origin: .zero, size: view.fittingSize)).size
        guard size != window.frame.size else { return }
        let origin = CGPoint(x: window.frame.minX, y: window.frame.maxY - size.height)
        window.setFrame(CGRect(origin: origin, size: size), display: true)
    }
}
