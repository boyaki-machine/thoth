//
//  SecureTOTPProgressView.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// ワンタイムパスワードが切り替わるまでの残り時間を示す細い棒。
///
/// `NSProgressIndicator` は進む向きのアニメーションが付き、減っていく表示に向かないため
/// 自分で描く。残り秒数は隣に文字でも出すので、色や長さだけに頼らない。
final class SecureTOTPProgressView: NSView {

    /// 残りの割合（0...1）
    var fraction: CGFloat = 0 {
        didSet { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        let radius = bounds.height / 2
        NSColor.quaternaryLabelColor.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
        var filled = bounds
        filled.size.width *= fraction
        guard filled.width > 0 else { return }
        NSColor.controlAccentColor.setFill()
        NSBezierPath(roundedRect: filled, xRadius: radius, yRadius: radius).fill()
    }
}
