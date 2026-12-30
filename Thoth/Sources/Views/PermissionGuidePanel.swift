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
/// - 許可されたら表示を切り替える（許可の変化は通知されないため、表示中だけ 1 秒ごとに調べる）
final class PermissionGuidePanel: NSPanel {

    private static var current: PermissionGuidePanel?
    static let contentWidth: CGFloat = 440
    private static let margin: CGFloat = 20

    private let guide: PermissionGuide
    private let service: AccessibilityService
    private var statusTimer: Timer?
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

    init(guide: PermissionGuide, service: AccessibilityService) {
        self.guide = guide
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
            stepRow(number: content.steps.count > 1 ? "\(index + 1)." : "▶", text: step)
        }
        rows += content.notes.map { label($0, font: small, color: .secondaryLabelColor) }
        statusLabel.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        statusLabel.isSelectable = false
        rows.append(statusLabel)
        let buttons = buttonRow(allowTitle: content.allowButtonTitle)
        rows.append(buttons)

        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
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

    /// 次に押すボタンを右端に置いて目立たせる。アプリ名の長いボタンが入りきらないことがあるので縦に並べる
    private func buttonRow(allowTitle: String?) -> NSView {
        let settingsButton = NSButton(title: L10n.permissionGuideOpenSettings, target: self, action: #selector(openSettings))
        closeButton.target = self
        closeButton.action = #selector(closeGuide)
        let row = NSStackView(views: [NSView(), closeButton, settingsButton])
        guard let allowTitle = allowTitle else {
            settingsButton.keyEquivalent = "\r"
            return row
        }
        let allowButton = NSButton(title: allowTitle, target: self, action: #selector(requestTargetPermission))
        allowButton.keyEquivalent = "\r"
        allowButton.lineBreakMode = .byTruncatingMiddle
        allowButton.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let column = NSStackView(views: [allowButton, row])
        column.orientation = .vertical
        column.alignment = .trailing
        row.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true
        return column
    }

    // MARK: - Actions
    @objc private func openSettings() {
        service.openSettings()
    }

    @objc private func requestTargetPermission() {
        guard case .targetNotAllowed(let target) = guide, let bundleIdentifier = target.bundleIdentifier else { return }
        service.requestPermission(forBundleIdentifier: bundleIdentifier)
    }

    @objc private func closeGuide() {
        close()
    }
}
