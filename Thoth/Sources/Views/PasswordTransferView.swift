//
//  PasswordTransferView.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

// MARK: - Auto Hide

/// パスワードや QR コードを出しっぱなしにしないための見張り。
/// 決まった時間が過ぎるか、Thoth が非アクティブになったら `onExpire` を呼ぶ
final class AutoHideTimer {

    private let onExpire: () -> Void
    private var timer: Timer?
    private var observer: NSObjectProtocol?

    var isRunning: Bool { timer != nil }

    init(onExpire: @escaping () -> Void) {
        self.onExpire = onExpire
    }

    deinit {
        stop()
    }

    /// 見張りを始める。動いているときは時間を数え直す
    func start(after interval: TimeInterval = SecureFieldRowView.revealTimeout) {
        stop()
        let timer = Timer(timeInterval: interval, repeats: false) { [weak self] _ in self?.expire() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.expire() }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if let observer = observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
    }

    private func expire() {
        stop()
        onExpire()
    }
}

// MARK: - Transfer View

/// 「ほかの Mac に渡す」で出す、QR コードと 3 つの手順。
///
/// QR コードにはパスワードがそのまま入っているため、押したときだけ作り、
/// 30 秒たつか Thoth が非アクティブになると画像ごと捨てる
final class PasswordTransferView: FramedView {

    static let key = "⌘K"

    private enum Layout {
        static let imageSize: CGFloat = 176
        static let badgeSize: CGFloat = 18
    }

    /// 閉じたとき（ボタン・時間切れのどちらでも）に呼ぶ
    var onClose: (() -> Void)?

    let closeButton = NSButton()
    private let imageView = NSImageView()
    private lazy var autoHide = AutoHideTimer { [weak self] in self?.close() }

    var isShowingCode: Bool { imageView.image != nil }

    init() {
        super.init()
        isHidden = true
        let title = NSTextField(labelWithString: L10n.transferTitle)
        title.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        closeButton.title = L10n.transferHide
        closeButton.bezelStyle = .rounded
        closeButton.target = self
        closeButton.action = #selector(close)
        closeButton.toolTip = Self.key

        // ドット境界が滲まないよう最近傍補間で拡大する
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.wantsLayer = true
        imageView.layer?.magnificationFilter = .nearest
        imageView.setAccessibilityLabel(L10n.transferTitle)
        NSLayoutConstraint.activate([
            imageView.widthAnchor.constraint(equalToConstant: Layout.imageSize),
            imageView.heightAnchor.constraint(equalToConstant: Layout.imageSize)
        ])

        let steps = [L10n.transferStep1, L10n.transferStep2, L10n.transferStep3].enumerated().map { index, text in
            Self.makeStep(index + 1, text)
        }
        let body = DialogLayout.row([imageView, DialogLayout.column(steps, spacing: 10)], spacing: 16)
        let header = DialogLayout.row([title, DialogLayout.spacer(), closeButton])
        let stack = DialogLayout.column([header, body, DialogLayout.note(L10n.transferWarning)], spacing: 10)
        header.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        embed(stack)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static func makeStep(_ number: Int, _ text: String) -> NSView {
        let badge = NSImageView()
        badge.image = NSImage(systemSymbolName: "\(number).circle.fill", accessibilityDescription: "\(number)")
        badge.contentTintColor = .secondaryLabelColor
        badge.widthAnchor.constraint(equalToConstant: Layout.badgeSize).isActive = true
        let label = NSTextField(wrappingLabelWithString: text)
        label.isSelectable = false
        label.font = .systemFont(ofSize: 12)
        let row = DialogLayout.row([badge, label])
        row.alignment = .top
        return row
    }

    /// QR コードを出す。
    /// - Returns: 空、または QR コードに入りきらない長さなら false
    func show(_ password: String) -> Bool {
        guard let image = CryptoPasswordQRCodec.generateQRImage(for: password) else { return false }
        imageView.image = image
        isHidden = false
        autoHide.start()
        return true
    }

    @objc func close() {
        autoHide.stop()
        guard isShowingCode else { return }
        imageView.image = nil
        isHidden = true
        onClose?()
    }
}
