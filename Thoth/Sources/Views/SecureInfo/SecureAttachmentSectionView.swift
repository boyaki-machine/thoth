//
//  SecureAttachmentSectionView.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// 右ペインの最下部に置く添付欄。見出しとボタン、添付ファイルの行、追加している途中の行を並べる
final class SecureAttachmentSectionView: NSView {

    /// 追加している途中、または追加できなかったファイル
    struct Pending: Equatable {
        let id: UUID
        let itemID: String
        let name: String
        /// 追加できなかった理由。追加している途中なら nil
        var failure: String?
    }

    var onAttach: (() -> Void)?
    var onDownloadAll: (() -> Void)?
    var onDismissFailure: ((UUID) -> Void)?
    /// 行を作ったときに、操作の受け口をつなぐ
    var configureRow: ((SecureAttachmentRowView) -> Void)?

    let titleLabel = NSTextField(labelWithString: L10n.secureAttachments)
    let summaryLabel = NSTextField(labelWithString: "")
    let attachButton = NSButton()
    let downloadAllButton = NSButton()
    let noteLabel = NSTextField(wrappingLabelWithString: "")
    private let box = NSBox()
    private let rowStack = NSStackView()
    private(set) var pendingRows: [NSView] = []

    var rows: [SecureAttachmentRowView] { rowStack.arrangedSubviews.compactMap { $0 as? SecureAttachmentRowView } }

    init() {
        super.init(frame: .zero)
        setupUI()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - Content

    /// 並べ直す。続けて出すファイルの行は作り直さず、入力中の名前やメモを保つ
    func show(_ fields: [SecureMenuItem.Field], pending: [Pending], isReadOnly: Bool, isAvailable: (SecureMenuItem.Field) -> Bool) {
        let reusable = Dictionary(rows.filter { $0.isReadOnly == isReadOnly }.map { ($0.field.fieldID, $0) },
                                  uniquingKeysWith: { first, _ in first })
        let updated = fields.map { field -> SecureAttachmentRowView in
            if let row = reusable[field.fieldID] {
                row.update(field: field, isFileAvailable: isAvailable(field))
                return row
            }
            let row = SecureAttachmentRowView(field: field, isReadOnly: isReadOnly, isFileAvailable: isAvailable(field))
            configureRow?(row)
            return row
        }
        for row in rows where !updated.contains(where: { $0 === row }) { remove(row) }
        pendingRows.forEach(remove)
        for (index, row) in updated.enumerated() where rowStack.arrangedSubviews[safe: index] !== row {
            insert(row, at: index)
        }
        pendingRows = pending.map(makePendingRow)
        pendingRows.forEach { insert($0, at: rowStack.arrangedSubviews.count) }

        updated.forEach { $0.separatorLine.isHidden = false }
        if pendingRows.isEmpty { updated.last?.separatorLine.isHidden = true }
        box.isHidden = rowStack.arrangedSubviews.isEmpty
        let size = fields.compactMap { $0.attachment?.size }.reduce(0, +)
        summaryLabel.stringValue = fields.isEmpty ? ""
            : L10n.secureAttachmentsSummaryFormat(fields.count, ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
        downloadAllButton.isHidden = fields.count < 2
        attachButton.isHidden = isReadOnly
        let hints = [isReadOnly ? nil : L10n.secureAttachmentsDropHint, fields.isEmpty ? nil : L10n.secureAttachmentsPlaintextNote]
        noteLabel.stringValue = hints.compactMap { $0 }.joined(separator: " ")
        isHidden = isReadOnly && fields.isEmpty
    }

    /// 前のアイテムの行を、入力の通知が届かないようにしてから外す
    func clear() {
        rows.forEach(remove)
        pendingRows.forEach(remove)
        pendingRows = []
    }

    private func remove(_ view: NSView) {
        if let row = view as? SecureAttachmentRowView {
            row.nameField.delegate = nil
            row.noteField.delegate = nil
        }
        rowStack.removeArrangedSubview(view)
        view.removeFromSuperview()
    }

    private func insert(_ view: NSView, at index: Int) {
        rowStack.insertArrangedSubview(view, at: index)
        view.widthAnchor.constraint(equalTo: rowStack.widthAnchor).isActive = true
    }

    /// 追加先だと分かるように、枠の色を変える
    var isDropTarget = false {
        didSet {
            guard isDropTarget != oldValue else { return }
            box.borderColor = isDropTarget ? .controlAccentColor : .separatorColor
            noteLabel.textColor = isDropTarget ? .controlAccentColor : .secondaryLabelColor
            needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard isDropTarget else { return }
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 9, yRadius: 9)
        NSColor.controlAccentColor.withAlphaComponent(0.1).setFill()
        path.fill()
        path.setLineDash([6, 4], count: 2, phase: 0)
        path.lineWidth = 2
        NSColor.controlAccentColor.setStroke()
        path.stroke()
    }

    // MARK: - Pending

    private func makePendingRow(_ pending: Pending) -> NSView {
        let name = NSTextField(labelWithString: pending.name)
        name.lineBreakMode = .byTruncatingMiddle
        name.setContentCompressionResistancePriority(.init(200), for: .horizontal)
        let status = NSTextField(wrappingLabelWithString: pending.failure ?? L10n.secureAttachmentSaving)
        status.isSelectable = false
        status.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        status.textColor = pending.failure == nil ? .secondaryLabelColor : .systemOrange
        // 横に並べると、幅が狭いときに名前が消えるので、上下に重ねる
        let texts = NSStackView(views: [name, status])
        texts.orientation = .vertical
        texts.alignment = .leading
        texts.spacing = 2
        texts.edgeInsets = NSEdgeInsets(top: 9, left: 0, bottom: 9, right: 0)
        texts.setHuggingPriority(.init(1), for: .horizontal)
        var views: [NSView] = [texts]
        if pending.failure == nil {
            let indicator = NSProgressIndicator()
            indicator.style = .spinning
            indicator.controlSize = .small
            indicator.startAnimation(nil)
            views.insert(indicator, at: 0)
        } else {
            let close = ClosureButton { [weak self] in self?.onDismissFailure?(pending.id) }
            close.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: L10n.close)
            close.toolTip = L10n.close
            close.isBordered = false
            views.append(close)
        }
        let row = NSStackView(views: views)
        row.spacing = 10
        row.edgeInsets = NSEdgeInsets(top: 0, left: 16, bottom: 0, right: 14)
        return row
    }

    // MARK: - Layout

    private func setupUI() {
        translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        summaryLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        summaryLabel.textColor = .secondaryLabelColor
        summaryLabel.lineBreakMode = .byTruncatingTail
        summaryLabel.setContentCompressionResistancePriority(.init(100), for: .horizontal)
        summaryLabel.setContentHuggingPriority(.init(1), for: .horizontal)
        for (button, title, symbol, action) in [
            (downloadAllButton, L10n.secureAttachmentsDownloadAll, "arrow.down.to.line", #selector(downloadAllTapped)),
            (attachButton, L10n.secureAttachmentsAdd, "plus", #selector(attachTapped))
        ] {
            button.title = title
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            button.imagePosition = .imageLeading
            button.bezelStyle = .rounded
            button.controlSize = .small
            button.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            button.target = self
            button.action = action
        }
        attachButton.toolTip = ShortcutHint.toolTip(L10n.secureAttachmentsAdd, "⇧⌘A")
        noteLabel.isSelectable = false
        noteLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        noteLabel.textColor = .secondaryLabelColor
        rowStack.orientation = .vertical
        rowStack.alignment = .leading
        rowStack.spacing = 0
        rowStack.translatesAutoresizingMaskIntoConstraints = false
        box.boxType = .custom
        box.titlePosition = .noTitle
        box.fillColor = .clear
        box.borderColor = .separatorColor
        box.cornerRadius = CPYSecureInfoDetailViewController.Layout.boxCornerRadius
        box.contentViewMargins = .zero
        box.contentView = rowStack

        let header = NSStackView(views: [titleLabel, summaryLabel, downloadAllButton, attachButton])
        header.spacing = 8
        let stack = NSStackView(views: [header, box, noteLabel])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ] + [header, box, noteLabel].map { $0.widthAnchor.constraint(equalTo: stack.widthAnchor) })
        if let content = box.contentView {
            NSLayoutConstraint.activate([
                rowStack.topAnchor.constraint(equalTo: box.topAnchor),
                rowStack.bottomAnchor.constraint(equalTo: box.bottomAnchor),
                rowStack.leadingAnchor.constraint(equalTo: box.leadingAnchor),
                rowStack.trailingAnchor.constraint(equalTo: box.trailingAnchor)
            ])
            content.setAccessibilityLabel(L10n.secureAttachments)
        }
    }

    @objc private func attachTapped() { onAttach?() }
    @objc private func downloadAllTapped() { onDownloadAll?() }
}

/// 押したときの処理を直接渡すボタン
final class ClosureButton: NSButton {

    private let handler: () -> Void

    init(handler: @escaping () -> Void) {
        self.handler = handler
        super.init(frame: .zero)
        target = self
        action = #selector(tapped)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func tapped() { handler() }
}

// MARK: - Drop

/// Finder などからのファイルを受け取る、右ペインの土台
final class SecureAttachmentDropView: NSView {

    var acceptsFiles: () -> Bool = { false }
    var onFilesDropped: (([URL]) -> Void)?
    var onTargetChanged: ((Bool) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    static func fileURLs(in pasteboard: NSPasteboard) -> [URL] {
        return pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard acceptsFiles(), !Self.fileURLs(in: sender.draggingPasteboard).isEmpty else { return [] }
        onTargetChanged?(true)
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { onTargetChanged?(false) }
    override func draggingEnded(_ sender: NSDraggingInfo) { onTargetChanged?(false) }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = Self.fileURLs(in: sender.draggingPasteboard)
        guard acceptsFiles(), !urls.isEmpty else { return false }
        onFilesDropped?(urls)
        return true
    }
}
