//
//  PickerPanelParts.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//
//  メインメニュー（コピー履歴）とセキュアメニューが共有する、行・キーの札・下端の案内
//

import Cocoa
import Magnet

// MARK: - Shortcut Text

extension KeyCombo {
    /// 画面に出すキーの表記（`⇧⌘V`）。修飾キーの 2 度押しは記号を 2 つ並べる
    var displayText: String {
        let symbols = keyEquivalentModifierMaskString
        return doubledModifiers ? symbols + symbols : symbols + keyEquivalent.uppercased()
    }
}

// MARK: - Key Cap

/// 1 文字のキーを枠で囲んだ札。「この文字を押せば動く」ことを示す。
/// クリックは下の部品へ通す
final class PickerKeyCapView: NSView {

    private enum Layout {
        static let height: CGFloat = 18
        static let minWidth: CGFloat = 18
        static let sidePadding: CGFloat = 5
        static let cornerRadius: CGFloat = 4
    }

    var key = "" {
        didSet {
            invalidateIntrinsicContentSize()
            needsDisplay = true
        }
    }

    /// 選択中の行に載っているか（地が青くなるので白で描く）
    var isOnSelection = false {
        didSet { needsDisplay = true }
    }

    private var text: NSAttributedString {
        return NSAttributedString(string: key, attributes: [
            .font: NSFont.systemFont(ofSize: 11),
            .foregroundColor: isOnSelection ? NSColor.alternateSelectedControlTextColor : NSColor.secondaryLabelColor
        ])
    }

    override var intrinsicContentSize: NSSize {
        return NSSize(width: max(Layout.minWidth, ceil(text.size().width) + Layout.sidePadding * 2), height: Layout.height)
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let border = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
                                  xRadius: Layout.cornerRadius, yRadius: Layout.cornerRadius)
        (isOnSelection ? NSColor.alternateSelectedControlTextColor.withAlphaComponent(0.6) : NSColor.secondaryLabelColor.withAlphaComponent(0.45)).setStroke()
        border.stroke()
        let size = text.size()
        text.draw(at: CGPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2))
    }
}

// MARK: - Rows

/// 行の右端に置くもの
enum PickerRowAccessory: Equatable {
    case none
    /// 右（または左）のパネルに続きがある
    case disclosure
    /// この文字を押すと、この行が動く
    case key(String)
}

/// 選択色を角丸で塗る行。サブパネルはキー入力を受け取るウィンドウにならないため、
/// 標準のままだと選んでいる行が灰色になり、どちらを操作しているか分からない
final class PickerRowView: NSTableRowView {

    private static let inset: CGFloat = 6

    override var isEmphasized: Bool {
        get { true }
        set { super.isEmphasized = newValue }
    }

    override func drawSelection(in dirtyRect: NSRect) {
        guard isSelected else { return }
        NSColor.selectedContentBackgroundColor.setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: Self.inset, dy: 0), xRadius: 5, yRadius: 5).fill()
    }
}

/// アイコン・題名・右端の札を並べた 1 行。補助の行（ラベル）を付けると 2 段になる
final class PickerRowCell: NSTableCellView {

    enum Layout {
        static let sidePadding: CGFloat = 14
        static let iconSize: CGFloat = 16
        static let iconGap: CGFloat = 7
        static let accessoryGap: CGFloat = 8
        /// 題名以外が占める幅（サブパネルの幅の計算に使う）
        static let chromeWidth: CGFloat = sidePadding * 2 + iconSize + iconGap + accessoryGap + 20 + 6
    }

    private let iconView = NSImageView()
    let titleLabel = NSTextField(labelWithString: "")
    let captionLabel = NSTextField(labelWithString: "")
    private let chevronView = NSImageView()
    private let keyCap = PickerKeyCapView()
    private var iconWidth: NSLayoutConstraint?
    private var iconGap: NSLayoutConstraint?

    private(set) var accessory: PickerRowAccessory = .none
    /// サムネイルのような色のある画像は、選択中も塗り替えない
    private var usesTint = true

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier
        textField = titleLabel
        imageView = iconView

        for label in [titleLabel, captionLabel] {
            label.lineBreakMode = .byTruncatingTail
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        titleLabel.font = .systemFont(ofSize: NSFont.systemFontSize)
        captionLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        iconView.imageScaling = .scaleProportionallyDown
        chevronView.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .medium))

        let labels = NSStackView(views: [captionLabel, titleLabel])
        labels.orientation = .vertical
        labels.alignment = .leading
        labels.spacing = 1
        let accessories = NSStackView(views: [chevronView, keyCap])
        accessories.setHuggingPriority(.required, for: .horizontal)
        [iconView, labels, accessories].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            addSubview($0)
        }
        let width = iconView.widthAnchor.constraint(equalToConstant: Layout.iconSize)
        let gap = labels.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: Layout.iconGap)
        iconWidth = width
        iconGap = gap
        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Layout.sidePadding),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.heightAnchor.constraint(equalToConstant: Layout.iconSize),
            width, gap,
            labels.centerYAnchor.constraint(equalTo: centerYAnchor),
            labels.trailingAnchor.constraint(lessThanOrEqualTo: accessories.leadingAnchor, constant: -Layout.accessoryGap),
            accessories.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Layout.sidePadding),
            accessories.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// - Parameters:
    ///   - icon: nil なら題名を左端へ詰める
    ///   - caption: 題名の上に小さく出すラベル。nil なら 1 段の行
    func configure(title: String, icon: NSImage? = nil, caption: String? = nil, accessory: PickerRowAccessory = .none) {
        titleLabel.stringValue = title
        captionLabel.stringValue = caption ?? ""
        captionLabel.isHidden = caption == nil
        usesTint = true
        setIcon(icon, reservesSpace: icon != nil)
        self.accessory = accessory
        chevronView.isHidden = accessory != .disclosure
        if case .key(let key) = accessory {
            keyCap.key = key
            keyCap.isHidden = false
        } else {
            keyCap.isHidden = true
        }
        updateColors()
    }

    /// あとから読み込むサムネイルの場所を空けておく
    func reserveThumbnail() {
        usesTint = false
        setIcon(nil, reservesSpace: true)
        updateColors()
    }

    private func setIcon(_ icon: NSImage?, reservesSpace: Bool) {
        iconView.image = icon
        iconWidth?.constant = reservesSpace ? Layout.iconSize : 0
        iconGap?.constant = reservesSpace ? Layout.iconGap : 0
    }

    override var backgroundStyle: NSView.BackgroundStyle {
        didSet { updateColors() }
    }

    private func updateColors() {
        let isSelected = backgroundStyle == .emphasized
        let selectedColor = NSColor.alternateSelectedControlTextColor
        titleLabel.textColor = isSelected ? selectedColor : .labelColor
        captionLabel.textColor = isSelected ? selectedColor : .secondaryLabelColor
        iconView.contentTintColor = usesTint ? (isSelected ? selectedColor : .secondaryLabelColor) : nil
        chevronView.contentTintColor = isSelected ? selectedColor : .secondaryLabelColor
        keyCap.isOnSelection = isSelected
    }
}

/// 見出しの行。右端に、その一覧を直接開くキーを出す
final class PickerHeaderCell: NSTableCellView {

    let shortcutLabel = NSTextField(labelWithString: "")

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier
        let titleLabel = NSTextField(labelWithString: "")
        textField = titleLabel
        titleLabel.font = .boldSystemFont(ofSize: NSFont.systemFontSize - 1)
        titleLabel.textColor = .labelColor
        shortcutLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        shortcutLabel.textColor = .secondaryLabelColor
        for label in [titleLabel, shortcutLabel] {
            label.translatesAutoresizingMaskIntoConstraints = false
            addSubview(label)
            label.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: PickerRowCell.Layout.sidePadding),
            shortcutLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -PickerRowCell.Layout.sidePadding)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - Key Guide

/// パネルの下端に出す、基本操作の案内
final class PickerKeyGuideView: NSView {

    static let height: CGFloat = 26

    private let label = NSTextField(labelWithString: PickerKeyGuideView.text(opensLeft: false))

    /// サブパネルを左側に出したときは ← で開くので、案内の矢印も合わせる
    var opensLeft = false {
        didSet { label.stringValue = Self.text(opensLeft: opensLeft) }
    }

    static func text(opensLeft: Bool) -> String {
        return ["↑↓ \(L10n.keyGuideMove)", "\(opensLeft ? "←" : "→") \(L10n.keyGuideOpen)",
                "⏎ \(L10n.keyGuidePaste)", "esc \(L10n.keyGuideClose)"].joined(separator: "   ")
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        label.font = .systemFont(ofSize: 10)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let line = NSBox()
        line.boxType = .separator
        for view in [label, line] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            line.topAnchor.constraint(equalTo: topAnchor),
            line.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            line.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: PickerRowCell.Layout.sidePadding),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -PickerRowCell.Layout.sidePadding),
            label.centerYAnchor.constraint(equalTo: centerYAnchor, constant: 1),
            heightAnchor.constraint(equalToConstant: Self.height)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - Search Field

extension PickerPanelSupport {
    /// 検索欄の右端に「/ で移れる」ことを示す札を重ねる
    static func addSearchKeyCap(_ keyCap: PickerKeyCapView, over searchField: NSSearchField) {
        keyCap.key = "/"
        keyCap.translatesAutoresizingMaskIntoConstraints = false
        searchField.superview?.addSubview(keyCap, positioned: .above, relativeTo: searchField)
        NSLayoutConstraint.activate([
            keyCap.trailingAnchor.constraint(equalTo: searchField.trailingAnchor, constant: -5),
            keyCap.centerYAnchor.constraint(equalTo: searchField.centerYAnchor)
        ])
    }

    /// 入力中は「/」も文字として入るので札を消す（消去ボタンとも重なる）
    static func updateSearchKeyCap(_ keyCap: PickerKeyCapView, for searchField: NSSearchField) {
        keyCap.isHidden = searchField.currentEditor() != nil || !searchField.stringValue.isEmpty
    }
}
