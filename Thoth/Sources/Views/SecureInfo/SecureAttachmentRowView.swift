//
//  SecureAttachmentRowView.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa
import UniformTypeIdentifiers

/// 添付ファイル 1 つ分の行。`[アイコン] [名前 / メモ] [大きさ / 日時] [⬇][⋯]` の順に並べる。
/// 行の何も無いところを掴んで Finder などへドラッグすると、復号して取り出せる
final class SecureAttachmentRowView: NSView {

    private enum Layout {
        static let minimumHeight: CGFloat = 50
        static let verticalPadding: CGFloat = 8
        static let sidePadding: CGFloat = 12
        static let iconSize: CGFloat = 30
        static let buttonSize: CGFloat = 22
        /// 名前とメモの 1 行目を合わせた高さ。メモが伸びても、アイコンとボタンはここにそろえる
        static let firstLinesHeight: CGFloat = 34
        static let spacing: CGFloat = 10
        static let dragThreshold: CGFloat = 4
    }

    private(set) var field: SecureMenuItem.Field
    let isReadOnly: Bool
    /// 本体が保存先にあるか
    private(set) var isFileAvailable: Bool

    var onRenamed: ((SecureMenuItem.Field, String) -> Void)?
    var onNoteEdited: ((SecureMenuItem.Field, String) -> Void)?
    var onEditingEnded: (() -> Void)?
    var onDownload: ((SecureMenuItem.Field) -> Void)?
    var onReplace: ((SecureMenuItem.Field) -> Void)?
    var onRevealInFinder: ((SecureMenuItem.Field) -> Void)?
    var onDelete: ((SecureMenuItem.Field) -> Void)?
    /// ドラッグで渡すものを作る
    var makeDragItem: ((SecureMenuItem.Field) -> NSPasteboardWriting?)?

    let iconView = PassthroughImageView()
    let nameField = NSTextField(string: "")
    let noteField = GrowingTextField(string: "")
    let sizeLabel = NSTextField(labelWithString: "")
    let dateLabel = NSTextField(labelWithString: "")
    let downloadButton = NSButton()
    let moreButton = NSButton()
    let separatorLine = NSBox()
    private var mouseDownPoint: NSPoint?

    init(field: SecureMenuItem.Field, isReadOnly: Bool, isFileAvailable: Bool) {
        self.field = field
        self.isReadOnly = isReadOnly
        self.isFileAvailable = isFileAvailable
        super.init(frame: .zero)
        setupUI()
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - Content

    /// 内容を差し替える。入力中の欄は書き換えない
    func update(field: SecureMenuItem.Field, isFileAvailable: Bool) {
        self.field = field
        self.isFileAvailable = isFileAvailable
        refresh()
    }

    private func refresh() {
        let attachment = field.attachment
        if nameField.currentEditor() == nil { nameField.stringValue = field.label }
        if noteField.currentEditor() == nil { noteField.stringValue = attachment?.note ?? "" }
        let pathExtension = (field.label as NSString).pathExtension
        iconView.image = NSWorkspace.shared.icon(for: UTType(filenameExtension: pathExtension) ?? .data)
        sizeLabel.stringValue = ByteCountFormatter.string(fromByteCount: Int64(attachment?.size ?? 0), countStyle: .file)
        if isFileAvailable {
            dateLabel.stringValue = attachment.map { Self.dateFormatter.string(from: $0.updatedAt) } ?? ""
            dateLabel.textColor = .secondaryLabelColor
            dateLabel.toolTip = L10n.secureAttachmentUpdatedAt
        } else {
            dateLabel.stringValue = L10n.secureAttachmentMissing
            dateLabel.textColor = .systemOrange
            dateLabel.toolTip = L10n.secureAttachmentFileNotFound
        }
        downloadButton.isEnabled = isFileAvailable
        iconView.alphaValue = isFileAvailable ? 1 : 0.4
    }

    static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    // MARK: - Menu

    func makeActionMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        func add(_ title: String, _ action: Selector, isEnabled: Bool = true) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.isEnabled = isEnabled
            menu.addItem(item)
        }
        add(L10n.secureAttachmentDownload, #selector(downloadTapped), isEnabled: isFileAvailable)
        if !isReadOnly {
            add(L10n.secureAttachmentReplace, #selector(replaceSelected))
            add(L10n.secureAttachmentRename, #selector(renameSelected))
            add(L10n.secureAttachmentEditNote, #selector(editNoteSelected))
        }
        menu.addItem(NSMenuItem.separator())
        add(L10n.secureAttachmentRevealEncrypted, #selector(revealSelected), isEnabled: isFileAvailable)
        if !isReadOnly {
            menu.addItem(NSMenuItem.separator())
            add(L10n.secureAttachmentDelete, #selector(deleteSelected))
            menu.items.last?.attributedTitle = NSAttributedString(string: L10n.secureAttachmentDelete, attributes: [
                .foregroundColor: NSColor.systemRed, .font: NSFont.menuFont(ofSize: 0)
            ])
        }
        return menu
    }

    override func menu(for event: NSEvent) -> NSMenu? { makeActionMenu() }

    @objc private func moreTapped() {
        makeActionMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: moreButton.bounds.maxY + 4), in: moreButton)
    }

    @objc private func downloadTapped() { onDownload?(field) }
    @objc private func replaceSelected() { onReplace?(field) }
    @objc private func renameSelected() { window?.makeFirstResponder(nameField) }
    @objc private func editNoteSelected() { window?.makeFirstResponder(noteField) }
    @objc private func revealSelected() { onRevealInFinder?(field) }
    @objc private func deleteSelected() { onDelete?(field) }

    // MARK: - Layout

    private func setupUI() {
        translatesAutoresizingMaskIntoConstraints = false
        toolTip = isFileAvailable ? L10n.secureAttachmentDragHint : nil
        nameField.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .medium)
        nameField.setAccessibilityLabel(L10n.secureAttachmentName)
        noteField.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        noteField.placeholderString = isReadOnly ? "" : L10n.secureAttachmentNotePlaceholder
        noteField.setAccessibilityLabel(L10n.secureFieldDefaultLabelNote)
        for field in [nameField, noteField] {
            field.isBordered = false
            field.drawsBackground = false
            field.isEditable = !isReadOnly
            field.isSelectable = true
            field.delegate = self
            field.setContentHuggingPriority(.init(1), for: .horizontal)
            field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        nameField.lineBreakMode = .byTruncatingMiddle
        nameField.cell?.isScrollable = true
        noteField.lineBreakMode = .byWordWrapping
        noteField.cell?.wraps = true
        noteField.cell?.isScrollable = false
        noteField.setContentCompressionResistancePriority(.required, for: .vertical)
        noteField.setContentHuggingPriority(.required, for: .vertical)
        for label in [sizeLabel, dateLabel] {
            label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            label.textColor = .secondaryLabelColor
            label.alignment = .right
        }
        configure(downloadButton, symbol: "arrow.down.to.line", toolTip: L10n.secureAttachmentDownload, action: #selector(downloadTapped))
        configure(moreButton, symbol: "ellipsis", toolTip: L10n.secureInfoMoreActions, action: #selector(moreTapped))

        let texts = NSStackView(views: [nameField, noteField])
        texts.orientation = .vertical
        texts.alignment = .leading
        texts.spacing = 2
        let details = NSStackView(views: [sizeLabel, dateLabel])
        details.orientation = .vertical
        details.alignment = .trailing
        details.spacing = 3
        details.setHuggingPriority(.required, for: .horizontal)
        let row = NSStackView(views: [iconView, texts, details, downloadButton, moreButton])
        row.spacing = Layout.spacing
        row.alignment = .top
        row.setCustomSpacing(4, after: downloadButton)
        row.translatesAutoresizingMaskIntoConstraints = false
        separatorLine.boxType = .separator
        separatorLine.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        addSubview(separatorLine)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: Layout.minimumHeight),
            iconView.widthAnchor.constraint(equalToConstant: Layout.iconSize),
            iconView.heightAnchor.constraint(equalToConstant: Layout.firstLinesHeight),
            nameField.widthAnchor.constraint(equalTo: texts.widthAnchor),
            noteField.widthAnchor.constraint(equalTo: texts.widthAnchor),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Layout.sidePadding),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Layout.sidePadding),
            row.topAnchor.constraint(equalTo: topAnchor, constant: Layout.verticalPadding),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Layout.verticalPadding),
            separatorLine.leadingAnchor.constraint(equalTo: leadingAnchor),
            separatorLine.trailingAnchor.constraint(equalTo: trailingAnchor),
            separatorLine.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    private func configure(_ button: NSButton, symbol: String, toolTip: String, action: Selector) {
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: toolTip)
        button.toolTip = toolTip
        button.target = self
        button.action = action
        button.bezelStyle = .smallSquare
        button.isBordered = false
        button.contentTintColor = .secondaryLabelColor
        button.widthAnchor.constraint(equalToConstant: Layout.buttonSize).isActive = true
        button.heightAnchor.constraint(equalToConstant: Layout.firstLinesHeight).isActive = true
    }

    // MARK: - Drag out

    override func mouseDown(with event: NSEvent) {
        mouseDownPoint = event.locationInWindow
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = mouseDownPoint,
              hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > Layout.dragThreshold else { return }
        mouseDownPoint = nil
        guard isFileAvailable, let writer = makeDragItem?(field) else { return }
        let item = NSDraggingItem(pasteboardWriter: writer)
        item.setDraggingFrame(convert(iconView.bounds, from: iconView), contents: iconView.image)
        beginDraggingSession(with: [item], event: event, source: self)
    }
}

extension SecureAttachmentRowView: NSDraggingSource {

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        // このウィンドウに戻して、同じファイルを添付し直さないようにする
        return context == .outsideApplication ? .copy : []
    }
}

extension SecureAttachmentRowView: NSTextFieldDelegate {

    func controlTextDidChange(_ notification: Notification) {
        guard (notification.object as? NSTextField) === noteField else { return }
        onNoteEdited?(field, noteField.stringValue)
    }

    /// メモでは Return で改行する。書き終わりは Tab か、ほかの場所のクリック
    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard control === noteField, commandSelector == #selector(NSResponder.insertNewline(_:)) else { return false }
        textView.insertNewlineIgnoringFieldEditor(nil)
        return true
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        if (notification.object as? NSTextField) === nameField {
            let name = nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            // 名前が無いと、取り出すときに何のファイルか分からなくなる
            if name.isEmpty { nameField.stringValue = field.label } else if name != field.label { onRenamed?(field, name) }
        }
        onEditingEnded?()
    }
}

/// クリックを下の行に通す画像
final class PassthroughImageView: NSImageView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
