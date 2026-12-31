//
//  FileDropView.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// ファイルかフォルダを 1 つ受け取る枠。選んだものの名前も同じ場所に出す
final class FileDropView: FramedView {

    var onDrop: ((URL) -> Void)?
    /// 2 つ以上まとめてドロップされた
    var onRejectMultiple: (() -> Void)?
    var isEnabled = true {
        didSet { chooseButton.isEnabled = isEnabled }
    }

    let chooseButton = TabCapturingButton()
    let titleLabel = NSTextField(labelWithString: "")
    let noteLabel = DialogLayout.note()
    private let iconView = NSImageView()

    init() {
        super.init(isDashed: true, insets: NSEdgeInsets(top: 14, left: 14, bottom: 14, right: 14))
        titleLabel.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        noteLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        iconView.contentTintColor = .controlAccentColor
        iconView.symbolConfiguration = .init(pointSize: 22, weight: .regular)
        iconView.widthAnchor.constraint(equalToConstant: 30).isActive = true
        chooseButton.title = L10n.cryptoChoose
        chooseButton.bezelStyle = .rounded
        chooseButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        chooseButton.setContentHuggingPriority(.required, for: .horizontal)

        let texts = DialogLayout.column([titleLabel, noteLabel], spacing: 2)
        embed(DialogLayout.row([iconView, texts, DialogLayout.spacer(), chooseButton], spacing: 12))
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(symbol: String, title: String, note: String) {
        iconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        titleLabel.stringValue = title
        titleLabel.toolTip = title
        noteLabel.stringValue = note
    }

    // MARK: - Drag

    private func urls(in info: NSDraggingInfo) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        return info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard isEnabled, !urls(in: sender).isEmpty else { return [] }
        isHighlighted = true
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        isHighlighted = false
    }

    override func draggingEnded(_ sender: NSDraggingInfo) {
        isHighlighted = false
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        return accept(urls(in: sender))
    }

    /// 1 つだけ受け取る。どれを使うかを黙って決めない
    func accept(_ urls: [URL]) -> Bool {
        guard isEnabled, let url = urls.first else { return false }
        guard urls.count == 1 else {
            onRejectMultiple?()
            return false
        }
        onDrop?(url)
        return true
    }
}
