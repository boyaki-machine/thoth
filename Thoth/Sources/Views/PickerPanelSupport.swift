//
//  PickerPanelSupport.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Carbon
import Cocoa

/// 履歴・セキュアアイテムの選択パネルが共有する、配置の計算と部品。
/// 2 つのパネルは同じ見た目・同じ操作感にそろえているので、ここを 1 箇所で直せるようにする
enum PickerPanelSupport {

    /// 画面の端からこの分だけ離して置く
    static let screenInset: CGFloat = 4
    /// メインパネルとサブパネルの隙間
    static let subPanelGap: CGFloat = 4

    /// サブパネルの置き場所
    struct SubPanelPlacement: Equatable {
        let origin: NSPoint
        /// メインパネルの左側に置いたか（← → / h l の操作方向の入れ替えに使う）
        let isOnLeft: Bool
    }

    // MARK: - Presentation

    /// 選択パネル（メイン・サブ）のスタイル。**Thoth を前面にしないまま、表示してキー入力を受け取る。**
    ///
    /// ログイン画面のパスワード欄にいる間、そのアプリは入力の保護（Secure Input）をオンにしていて、
    /// macOS は他のアプリの前面化（`NSApp.activate`）を断る。前面化を前提にすると、そこでパネルが出ない。
    /// `.nonactivatingPanel` は後から付けても効かないので、必ず init で渡すこと
    static let styleMask: NSWindow.StyleMask = [.borderless, .nonactivatingPanel]

    /// パネルを出してから、表示できたかを記録するまでの時間。直後の値は画面の状態とずれる
    static let presentationCheckDelay: TimeInterval = 0.3

    /// 表示中のパネルにキー入力が届くようにする。前面のアプリは変えない
    static func makeKey(_ panel: NSPanel, focusing view: NSView) {
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(view)
    }

    /// パネルが実際に画面に出て、キー入力を受け取れる状態かを記録する（デバッグ情報がオンのときだけ書かれる）
    static func recordPresentation(of panel: NSPanel, menu: DebugEvent.Menu, hasReturnTarget: Bool) {
        DispatchQueue.main.asyncAfter(deadline: .now() + presentationCheckDelay) { [weak panel] in
            // 確かめる前に選び終えた・閉じたときは、出なかったのと区別がつかないので書かない
            guard let panel = panel, panel.isVisible else { return }
            DebugLog.shared.record(.pickerShown(menu: menu, onScreen: isOnScreen(panel), key: panel.isKeyWindow,
                                                thothActive: NSApp.isActive))
            DebugLog.shared.record(.pickerState(menu: menu, secureInput: IsSecureEventInputEnabled(),
                                                hasReturnTarget: hasReturnTarget))
        }
    }

    /// ウィンドウが実際に画面に出ているか。`isVisible` は、前面でないために隠されているときも true を返す
    static func isOnScreen(_ window: NSWindow) -> Bool {
        guard window.windowNumber > 0,
              let list = CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(window.windowNumber)) as? [[String: Any]]
        else { return false }
        return list.first?[kCGWindowIsOnscreen as String] as? Bool ?? false
    }

    // MARK: - Geometry

    /// 指定位置を含む画面の作業領域（画面が 1 枚も無いときは空の矩形）
    static func visibleFrame(containing point: NSPoint) -> NSRect {
        let screen = NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main
        return screen?.visibleFrame ?? .zero
    }

    /// 指定の矩形と重なる画面の作業領域（画面が 1 枚も無いときは空の矩形）
    static func visibleFrame(intersecting frame: NSRect) -> NSRect {
        let screen = NSScreen.screens.first { $0.frame.intersects(frame) } ?? NSScreen.main
        return screen?.visibleFrame ?? .zero
    }

    /// メインパネルの位置を決める（純粋関数）。カーソルの右下に出し、画面に収める
    static func panelOrigin(near point: NSPoint, panelSize: NSSize, visible: NSRect) -> NSPoint {
        return NSPoint(x: max(visible.minX + screenInset, min(point.x + 15, visible.maxX - panelSize.width - screenInset)),
                       y: max(visible.minY + screenInset, min(point.y - panelSize.height + 15, visible.maxY - panelSize.height - screenInset)))
    }

    /// サブパネルの位置を決める（純粋関数）。
    /// 右側を優先し、画面右端に収まらない場合はメインパネルに被せず左側へ配置する。
    /// 左側にも収まらない場合のみ右側でクランプする（被りは許容する最終手段）
    /// - Parameter rowTopY: サブパネルの上端をそろえる行の上端（画面座標）
    static func subPanelPlacement(mainFrame: NSRect, subPanelSize: NSSize, rowTopY: CGFloat, visible: NSRect) -> SubPanelPlacement {
        let rightX = mainFrame.maxX + subPanelGap
        let leftX = mainFrame.minX - subPanelGap - subPanelSize.width
        let originX: CGFloat
        var isOnLeft = false
        if rightX + subPanelSize.width <= visible.maxX - screenInset {
            originX = rightX
        } else if leftX >= visible.minX + screenInset {
            originX = leftX
            isOnLeft = true
        } else {
            originX = max(visible.minX + screenInset, min(rightX, visible.maxX - subPanelSize.width - screenInset))
        }
        let originY = max(visible.minY + screenInset, min(rowTopY - subPanelSize.height, visible.maxY - subPanelSize.height - screenInset))
        return SubPanelPlacement(origin: NSPoint(x: originX, y: originY), isOnLeft: isOnLeft)
    }

    /// 1 行のテキストを表示するセルを作る
    static func makeTextCell(identifier: NSUserInterfaceItemIdentifier, indent: CGFloat = 6) -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = identifier
        let textField = NSTextField(labelWithString: "")
        textField.lineBreakMode = .byTruncatingTail
        textField.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(textField)
        cell.textField = textField
        NSLayoutConstraint.activate([
            textField.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: indent),
            textField.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -6),
            textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }

    /// 区切り線の行を作る
    static func makeSeparatorView(identifier: NSUserInterfaceItemIdentifier) -> NSView {
        let view = NSView()
        view.identifier = identifier
        let box = NSBox()
        box.boxType = .separator
        box.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(box)
        NSLayoutConstraint.activate([
            box.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 6),
            box.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -6),
            box.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
        return view
    }
}

/// パネル外のクリックを検知するイベントモニタ（グローバル/ローカルの組）
final class PanelOutsideClickMonitor {

    private var monitors: [Any] = []

    /// 登録中のモニタ数（テストでのライフサイクル検証用）
    var count: Int { monitors.count }

    deinit { remove() }

    /// - Parameters:
    ///   - belongsToPanel: クリックされたウィンドウがパネル（群）に属するか
    ///   - onOutsideClick: パネルの外がクリックされたときに呼ばれる
    func install(belongsToPanel: @escaping (NSWindow?) -> Bool, onOutsideClick: @escaping () -> Void) {
        remove()
        let events: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        // 他のアプリのクリックはグローバルモニタにしか届かない
        let global = NSEvent.addGlobalMonitorForEvents(matching: events) { _ in onOutsideClick() }
        let local = NSEvent.addLocalMonitorForEvents(matching: events) { event in
            if !belongsToPanel(event.window) { onOutsideClick() }
            return event
        }
        monitors = [global, local].compactMap { $0 }
    }

    func remove() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
    }
}
