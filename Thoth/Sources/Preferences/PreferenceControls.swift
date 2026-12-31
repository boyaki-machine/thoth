//
//  PreferenceControls.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// 環境設定の部品。値は持たず、出すたびに設定から読む。
/// 別の場所（確認ダイアログの「今後表示しない」など）で変わった値も、開き直せば合う
protocol PreferenceControl: NSView {
    /// 設定の値を読み直して、表示と使える・使えないを合わせる
    func reload()
}

// MARK: - Switch

final class PreferenceSwitch: NSSwitch, PreferenceControl {

    private let read: () -> Bool
    private let write: (Bool) -> Void
    private let enabledWhen: () -> Bool

    init(read: @escaping () -> Bool, write: @escaping (Bool) -> Void, enabledWhen: @escaping () -> Bool) {
        self.read = read
        self.write = write
        self.enabledWhen = enabledWhen
        super.init(frame: .zero)
        controlSize = .small
        target = self
        action = #selector(valueChanged)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func reload() {
        state = read() ? .on : .off
        isEnabled = enabledWhen()
    }

    @objc private func valueChanged() {
        write(state == .on)
    }
}

// MARK: - Number

/// 件数や文字数の入力欄。入力を終えたときに保存し、数字でないか下限より小さければ元の値へ戻す
final class PreferenceNumberField: NSTextField, PreferenceControl, NSTextFieldDelegate {

    static let maximum = 99_999

    private let minimum: Int
    private let read: () -> Int
    private let write: (Int) -> Void
    private let enabledWhen: () -> Bool

    init(minimum: Int = 0, read: @escaping () -> Int, write: @escaping (Int) -> Void, enabledWhen: @escaping () -> Bool) {
        self.minimum = minimum
        self.read = read
        self.write = write
        self.enabledWhen = enabledWhen
        super.init(frame: .zero)
        alignment = .right
        delegate = self
        limitToRomanInput()
        widthAnchor.constraint(equalToConstant: 58).isActive = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 入力された文字を値にする。全角の数字も受け付ける
    static func value(from text: String, minimum: Int = 0) -> Int? {
        let halfWidth = text.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? text
        guard let number = Int(halfWidth.trimmingCharacters(in: .whitespaces)), number >= minimum else { return nil }
        return min(number, maximum)
    }

    func reload() {
        // 入力の途中で書き換えない
        guard currentEditor() == nil else { return }
        stringValue = String(read())
        isEnabled = enabledWhen()
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        if let number = Self.value(from: stringValue, minimum: minimum), number != read() { write(number) }
        stringValue = String(read())
    }
}

// MARK: - Pop Up

final class PreferencePopUp: NSPopUpButton, PreferenceControl {

    struct Item {
        let title: String
        let value: Int
        var image: NSImage?
    }

    private let items: [Item]
    private let read: () -> Int
    private let write: (Int) -> Void
    private let enabledWhen: () -> Bool

    init(items: [Item], read: @escaping () -> Int, write: @escaping (Int) -> Void, enabledWhen: @escaping () -> Bool) {
        self.items = items
        self.read = read
        self.write = write
        self.enabledWhen = enabledWhen
        super.init(frame: .zero, pullsDown: false)
        for item in items {
            let menuItem = NSMenuItem(title: item.title, action: nil, keyEquivalent: "")
            menuItem.image = item.image
            menu?.addItem(menuItem)
        }
        target = self
        action = #selector(valueChanged)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func reload() {
        selectItem(at: items.firstIndex { $0.value == read() } ?? 0)
        isEnabled = enabledWhen()
    }

    @objc private func valueChanged() {
        guard let item = items[safe: indexOfSelectedItem] else { return }
        write(item.value)
    }
}

// MARK: - Card

/// 関連する行を枠でまとめた、環境設定の 1 区切り
final class PreferenceCardView: NSView {

    init(rows: [NSView]) {
        super.init(frame: .zero)
        var views = [NSView]()
        for row in rows {
            if !views.isEmpty {
                let line = NSBox()
                line.boxType = .separator
                views.append(line)
            }
            views.append(row)
        }
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 1),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -1),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 1),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -1)
        ] + views.map { $0.widthAnchor.constraint(equalTo: stack.widthAnchor) })
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
        NSColor.controlBackgroundColor.setFill()
        path.fill()
        NSColor.separatorColor.setStroke()
        path.stroke()
    }
}

/// 左に項目名（と補足）、右に操作する部品を置いた 1 行
final class PreferenceRowView: NSView {

    private enum Layout {
        static let sidePadding: CGFloat = 12
        static let verticalPadding: CGFloat = 7
        static let minHeight: CGFloat = 38
    }

    /// - Parameter note: 項目名の下に小さく出す補足
    init(title: String, note: String? = nil, controls: [NSView]) {
        super.init(frame: .zero)
        let titleLabel = NSTextField(wrappingLabelWithString: title)
        titleLabel.isSelectable = false
        var texts = [titleLabel]
        if let note = note {
            let noteLabel = NSTextField(wrappingLabelWithString: note)
            noteLabel.isSelectable = false
            noteLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            noteLabel.textColor = .secondaryLabelColor
            texts.append(noteLabel)
        }
        let labels = NSStackView(views: texts)
        labels.orientation = .vertical
        labels.alignment = .leading
        labels.spacing = 2
        let trailing = NSStackView(views: controls)
        trailing.spacing = 8
        trailing.setHuggingPriority(.required, for: .horizontal)
        for control in controls {
            control.setContentCompressionResistancePriority(.required, for: .horizontal)
            control.setAccessibilityLabel(title)
        }
        for view in [labels, trailing] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
            view.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
            view.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: Layout.verticalPadding).isActive = true
        }
        NSLayoutConstraint.activate([
            labels.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Layout.sidePadding),
            labels.trailingAnchor.constraint(equalTo: trailing.leadingAnchor, constant: -Layout.sidePadding),
            trailing.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Layout.sidePadding),
            heightAnchor.constraint(greaterThanOrEqualToConstant: Layout.minHeight)
        ])
        // 高さは中身に合わせて縮める（余った高さを行へ配らせない）
        let shrink = heightAnchor.constraint(equalToConstant: Layout.minHeight)
        shrink.priority = .defaultLow
        shrink.isActive = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
