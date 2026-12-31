//
//  ProgressSheet.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// 時間のかかる処理の間に出すシート。終わるまでウィンドウを操作させず、打ちかけの内容との食い違いを防ぐ
final class ProgressSheet {

    private var panel: NSPanel?

    func show(_ message: String, on window: NSWindow) {
        let indicator = NSProgressIndicator()
        indicator.style = .spinning
        indicator.controlSize = .small
        indicator.startAnimation(nil)
        let stack = NSStackView(views: [indicator, NSTextField(labelWithString: message)])
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 20, right: 24)

        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: stack.fittingSize), styleMask: [.titled],
                            backing: .buffered, defer: false)
        panel.contentView = stack
        self.panel = panel
        window.beginSheet(panel)
    }

    /// - Returns: 出したままだったか。画面ロックなどで先に閉じられていたら false（続きの処理を始めない）
    @discardableResult
    func hide() -> Bool {
        guard let panel = panel else { return false }
        let parent = panel.sheetParent
        parent?.endSheet(panel)
        panel.orderOut(nil)
        self.panel = nil
        return parent != nil
    }
}
