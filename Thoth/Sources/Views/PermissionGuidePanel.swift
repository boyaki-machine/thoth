//
//  PermissionGuidePanel.swift
//
//  Thoth
//
//  貼り付けの権限の設定方法を、設定が終わるまで手前に出しておくパネル
//

import Cocoa

/// 権限の設定方法を案内するパネル。
///
/// - システム設定を操作している間も手順を見られるように、閉じるまで手前に出しておく
/// - Thoth を前面にしない（`.nonactivatingPanel`）。貼り付けられなかったとき、
///   利用者はそのまま元のアプリで ⌘V を押せる
/// - モーダルにしない。表示中もクリップボードの監視と、秘匿値の時間切れの消去を止めない
/// - 許可されたら表示を切り替え、少し後に自分で閉じる（許可の変化は通知されないため、表示中だけ 1 秒ごとに調べる）
final class PermissionGuidePanel: NSPanel {

    private static var current: PermissionGuidePanel?
    static let contentWidth: CGFloat = 440
    private static let margin: CGFloat = 20

    private let guide: PermissionGuide
    private let service: AccessibilityService
    private let autoCloseDelay: TimeInterval
    private var statusTimer: Timer?
    private var isClosingScheduled = false
    private(set) var status: PermissionGuideStatus = .waiting

    let statusLabel = NSTextField(wrappingLabelWithString: "")
    let closeButton = NSButton(title: L10n.permissionGuideLater, target: nil, action: nil)

    /// 案内を出す。すでに出ていれば、新しい内容に置き換える
    static func present(_ guide: PermissionGuide) {
        current?.close()
        let panel = PermissionGuidePanel(guide: guide, service: AppEnvironment.current.accessibilityService)
        current = panel
        panel.placeAtTopRight()
        panel.orderFrontRegardless()
        panel.startWatching()
    }

    /// - Parameter autoCloseDelay: 許可された後、閉じるまでの時間（読み終えられる長さ）
    init(guide: PermissionGuide, service: AccessibilityService, autoCloseDelay: TimeInterval = 6) {
        self.guide = guide
        self.autoCloseDelay = autoCloseDelay
        self.service = service
        super.init(contentRect: NSRect(x: 0, y: 0, width: Self.contentWidth, height: 400),
                   styleMask: [.titled, .closable, .nonactivatingPanel], backing: .buffered, defer: true)
        let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Thoth"
        title = appName
        isReleasedWhenClosed = false
        level = .floating
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        worksWhenModal = true
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let content = PermissionGuideContent(guide: guide, perApp: service.supportsPerAppPermission, appName: appName)
        let view = makeContentView(content)
        contentView = view
        refreshStatus()
        setContentSize(view.fittingSize)
    }

    override func close() {
        statusTimer?.invalidate()
        statusTimer = nil
        super.close()
        if PermissionGuidePanel.current === self { PermissionGuidePanel.current = nil }
    }

    // MARK: - Status
    private func startWatching() {
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.refreshStatus() }
        RunLoop.main.add(timer, forMode: .common)
        statusTimer = timer
    }

    func refreshStatus() {
        status = PermissionGuideStatus(guide: guide, service: service)
        statusLabel.stringValue = status.message
        statusLabel.textColor = status == .waiting ? .secondaryLabelColor : .systemGreen
        closeButton.title = status == .waiting ? L10n.permissionGuideLater : L10n.close
        guard status != .waiting, !isClosingScheduled else { return }
        isClosingScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + autoCloseDelay) { [weak self] in self?.close() }
    }

    // MARK: - Layout
    /// システム設定のウィンドウに重なりにくい、画面の右上に置く
    private func placeAtTopRight() {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        setFrameTopLeftPoint(NSPoint(x: visible.maxX - frame.width - Self.margin, y: visible.maxY - Self.margin))
    }

    private func makeContentView(_ content: PermissionGuideContent) -> NSView {
        let small = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        var rows: [NSView] = [label(content.title, font: .boldSystemFont(ofSize: 15)), label(content.message)]
        rows += content.steps.enumerated().map { index, step in
            stepRow(number: "\(index + 1).", text: step)
        }
        let questions = content.notes.map { note in note.question.map { label($0, font: .boldSystemFont(ofSize: NSFont.smallSystemFontSize)) } }
        for (note, question) in zip(content.notes, questions) {
            if let question = question { rows.append(question) }
            rows.append(label(note.text, font: small, color: .secondaryLabelColor))
        }
        statusLabel.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        statusLabel.isSelectable = false
        if content.needsSetup { rows.append(statusLabel) }
        rows.append(buttonRow(needsSetup: content.needsSetup))

        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        questions.compactMap { $0 }.forEach { stack.setCustomSpacing(2, after: $0) }
        stack.edgeInsets = NSEdgeInsets(top: Self.margin, left: Self.margin, bottom: Self.margin, right: Self.margin)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let container = NSView()
        container.addSubview(stack)
        let innerWidth = Self.contentWidth - Self.margin * 2
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            container.widthAnchor.constraint(equalToConstant: Self.contentWidth)
        ] + rows.map { $0.widthAnchor.constraint(equalToConstant: innerWidth) })
        rows.compactMap { $0 as? NSTextField }.forEach { $0.preferredMaxLayoutWidth = innerWidth }
        return container
    }

    private func label(_ text: String, font: NSFont = .systemFont(ofSize: NSFont.systemFontSize),
                       color: NSColor = .labelColor) -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: text)
        field.font = font
        field.textColor = color
        field.isSelectable = false
        return field
    }

    private func stepRow(number: String, text: String) -> NSView {
        let numberWidth: CGFloat = 20
        let numberLabel = label(number, font: .boldSystemFont(ofSize: NSFont.systemFontSize))
        let textLabel = label(text)
        textLabel.preferredMaxLayoutWidth = Self.contentWidth - Self.margin * 2 - numberWidth - 8
        numberLabel.widthAnchor.constraint(equalToConstant: numberWidth).isActive = true
        let row = NSStackView(views: [numberLabel, textLabel])
        row.alignment = .firstBaseline
        row.spacing = 8
        return row
    }

    /// 次に押すボタンを右端に置いて目立たせる
    private func buttonRow(needsSetup: Bool) -> NSView {
        closeButton.target = self
        closeButton.action = #selector(closeGuide)
        guard needsSetup else { return NSStackView(views: [NSView(), closeButton]) }
        let settingsButton = NSButton(title: L10n.permissionGuideOpenSettings, target: self, action: #selector(openSettings))
        settingsButton.keyEquivalent = "\r"
        return NSStackView(views: [NSView(), closeButton, settingsButton])
    }

    // MARK: - Actions
    @objc private func openSettings() {
        service.openSettings()
    }

    @objc private func closeGuide() {
        close()
    }
}
