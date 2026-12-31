//
//  ShortcutHint.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// ⌘ を押している間だけボタンへ重ねる、ショートカットの札 1 枚分。
struct ShortcutHint {
    /// 札を重ねる場所
    enum Placement {
        /// 相手の下端の中央（ボタン）
        case bottom
        /// 相手の内側の右端（縦に並ぶ行。下端に出すと、次の行にかぶる）
        case trailing
    }

    /// 札を重ねる相手。画面に見えていない相手の札は出さない
    let view: NSView
    /// 札に書くキー（`⌘N` など）
    let key: String
    let placement: Placement

    init(_ view: NSView, _ key: String, placement: Placement = .bottom) {
        self.view = view
        self.key = key
        self.placement = placement
    }

    /// ツールチップの文言。押し続けなくても、カーソルを乗せればキーが分かるようにする
    static func toolTip(_ title: String, _ key: String) -> String {
        return "\(title) (\(key))"
    }
}

// MARK: - Layout

/// 札の出し方の規則（純粋関数だけを置く。ウィンドウ無しで確かめられる）
enum ShortcutHintLayout {

    /// ボタンの下端に札をどれだけ重ねるか。文字へかぶらない程度に留める
    static let overlap: CGFloat = 4
    /// ウィンドウの端との最小の余白
    static let edgeInset: CGFloat = 2
    /// 行の右端に出すときの、行の端との余白
    static let trailingInset: CGFloat = 6

    /// ショートカットを使おうとしているか。
    /// ⇧⌘ の組み合わせもあるため、⇧ は一緒に押されていてよい
    static func isHoldingCommand(_ flags: NSEvent.ModifierFlags) -> Bool {
        guard flags.contains(.command) else { return false }
        return flags.isDisjoint(with: [.control, .option])
    }

    /// 札の位置（左下原点のウィンドウ座標）。はみ出すときはウィンドウの内側へ寄せる
    static func badgeFrame(for target: CGRect, badgeSize: CGSize, in bounds: CGRect,
                           placement: ShortcutHint.Placement = .bottom) -> CGRect {
        let area = bounds.insetBy(dx: edgeInset, dy: edgeInset)
        let origin: CGPoint
        switch placement {
        case .bottom:
            origin = CGPoint(x: target.midX - badgeSize.width / 2, y: target.minY + overlap - badgeSize.height)
        case .trailing:
            origin = CGPoint(x: target.maxX - badgeSize.width - trailingInset, y: target.midY - badgeSize.height / 2)
        }
        let left = min(max(origin.x, area.minX), area.maxX - badgeSize.width)
        let bottom = min(max(origin.y, area.minY), area.maxY - badgeSize.height)
        return CGRect(origin: CGPoint(x: left, y: bottom), size: badgeSize)
    }
}

// MARK: - Badge

/// 札そのもの。クリックは下のボタンへ通す
final class ShortcutBadgeView: NSView {

    private enum Layout {
        static let height: CGFloat = 15
        static let sidePadding: CGFloat = 4
        static let cornerRadius: CGFloat = 4
    }

    let key: String

    init(key: String) {
        self.key = key
        super.init(frame: .zero)
        frame.size = CGSize(width: ceil(text.size().width) + Layout.sidePadding * 2, height: Layout.height)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var text: NSAttributedString {
        return NSAttributedString(string: key, attributes: [
            .font: NSFont.systemFont(ofSize: 10, weight: .semibold),
            .foregroundColor: NSColor.windowBackgroundColor
        ])
    }

    // 地と文字を入れ替えた配色にする。外観を切り替えても必ず読める組み合わせになる
    override func draw(_ dirtyRect: NSRect) {
        NSColor.labelColor.withAlphaComponent(1).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: Layout.cornerRadius, yRadius: Layout.cornerRadius).fill()
        let size = text.size()
        text.draw(at: CGPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2))
    }
}

// MARK: - Controller

/// ⌘ を押している間だけ、ウィンドウのボタンへショートカットの札を重ねる。
///
/// 札は**透明な子ウィンドウ**に描く。ボタンの隣へビューを足す方法では、
/// `NSStackView` や `NSSplitView` の並びを崩したり、隣の行の下へ隠れたりするため。
/// 子ウィンドウはキー操作もクリックも受け取らない。
///
/// 札に載るのはキーの名前だけで、画面の値は載らない。
final class ShortcutHintController {

    /// 押してから札を出すまでの間。⌘C のような慣れた操作のたびに札がちらつくのを防ぐ
    static let displayDelay: TimeInterval = 0.2

    /// 札の一覧。出すたびに聞くので、行を作り直す画面でも古い相手を持ち続けない
    private let hints: () -> [ShortcutHint]
    /// 札の出し入れに合わせて、画面側の案内文を切り替えるための通知
    var onVisibilityChanged: ((Bool) -> Void)?

    private(set) var isShowing = false
    private weak var window: NSWindow?
    private var overlay: NSPanel?
    private var eventMonitor: Any?
    private var resignObserver: NSObjectProtocol?
    private var delayTimer: Timer?

    init(hints: @escaping () -> [ShortcutHint]) {
        self.hints = hints
    }

    deinit {
        detach()
    }

    // MARK: - Command Key

    /// ⌘ を押したまま、`⏎`・`Esc` と書いた札のキーを押したか。
    /// 札は ⌘ を押している間に出るので、そのまま押しても効くようにする
    static func commandedKey(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> String? {
        guard modifiers.intersection([.command, .shift, .option, .control]) == .command else { return nil }
        switch keyCode {
        case 36, 76: return "⏎"
        case 53:     return "Esc"
        default:     return nil
        }
    }

    /// 札を付けたボタンのうち、押されたキーに当たるものを押す
    /// - Returns: 押せるボタンがあったか
    func performCommandedKey(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> Bool {
        guard let key = Self.commandedKey(keyCode: keyCode, modifiers: modifiers) else { return false }
        let buttons = hints().filter { $0.key == key }.compactMap { $0.view as? NSButton }
        guard let button = buttons.first(where: { $0.isEnabled && !$0.isHiddenOrHasHiddenAncestor }) else { return false }
        button.performClick(nil)
        return true
    }

    // MARK: - Attach

    /// ウィンドウが画面に出たら呼ぶ（`viewDidAppear`）
    func attach(to window: NSWindow?) {
        guard let window = window, eventMonitor == nil else { return }
        self.window = window
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { [weak self] event in
            guard let self = self else { return event }
            if event.type == .keyDown, event.window === self.window,
               self.performCommandedKey(keyCode: event.keyCode, modifiers: event.modifierFlags) { return nil }
            self.handle(event)
            return event
        }
        // ⌘Tab で離れると、⌘ を離した通知はこのアプリに届かない
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in
            self?.hide()
        }
    }

    /// ウィンドウが閉じるときに呼ぶ（`viewWillDisappear`）
    func detach() {
        hide()
        if let eventMonitor = eventMonitor { NSEvent.removeMonitor(eventMonitor) }
        if let resignObserver = resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        eventMonitor = nil
        resignObserver = nil
    }

    private func handle(_ event: NSEvent) {
        guard let window = window, window.isKeyWindow else { return }
        if event.type == .keyDown {
            // ショートカットで表示が変わったあとの相手へ、札を付け直す
            guard isShowing else { return }
            DispatchQueue.main.async { [weak self] in self?.refresh() }
            return
        }
        if ShortcutHintLayout.isHoldingCommand(event.modifierFlags) {
            scheduleShow()
        } else {
            hide()
        }
    }

    // MARK: - Show / Hide

    private func scheduleShow() {
        guard !isShowing, delayTimer == nil else { return }
        let timer = Timer(timeInterval: Self.displayDelay, repeats: false) { [weak self] _ in
            self?.delayTimer = nil
            self?.show()
        }
        RunLoop.main.add(timer, forMode: .common)
        delayTimer = timer
    }

    func show() {
        guard let window = window, window.isVisible else { return }
        let panel = NSPanel(contentRect: window.frame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        // 画面収録からの除外は親ウィンドウに合わせる
        panel.sharingType = window.sharingType
        panel.appearance = window.effectiveAppearance
        overlay = panel
        isShowing = true
        refresh()
        window.addChildWindow(panel, ordered: .above)
        onVisibilityChanged?(true)
    }

    func hide() {
        delayTimer?.invalidate()
        delayTimer = nil
        guard isShowing else { return }
        isShowing = false
        if let overlay = overlay {
            overlay.parent?.removeChildWindow(overlay)
            overlay.orderOut(nil)
        }
        overlay = nil
        onVisibilityChanged?(false)
    }

    private func refresh() {
        guard isShowing, let window = window, let content = overlay?.contentView else { return }
        content.subviews.forEach { $0.removeFromSuperview() }
        let bounds = CGRect(origin: .zero, size: window.frame.size)
        for badge in Self.makeBadges(for: hints(), in: bounds) { content.addSubview(badge) }
    }

    /// 見えている相手の札だけを組み立てる
    static func makeBadges(for hints: [ShortcutHint], in bounds: CGRect) -> [ShortcutBadgeView] {
        return hints.compactMap { hint in
            // スクロールで隠れた行の札が、枠の外に浮かないようにする
            guard !hint.view.isHiddenOrHasHiddenAncestor, !hint.view.visibleRect.isEmpty else { return nil }
            let badge = ShortcutBadgeView(key: hint.key)
            badge.frame = ShortcutHintLayout.badgeFrame(for: hint.view.convert(hint.view.bounds, to: nil),
                                                        badgeSize: badge.frame.size, in: bounds, placement: hint.placement)
            return badge
        }
    }
}
