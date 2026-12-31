//
//  MenuKeyTap.swift
//
//  Thoth
//
//  スニペットメニューを h/j/k/l で操作できるようにする
//

import Cocoa

/// メニューを開いている間だけキー入力を受け取り、h/j/k/l を矢印キーに変える（CGEvent tap）。
///
/// NSMenu は NSEventTrackingRunLoopMode で独自イベントループを持つためローカルイベントモニタは機能しない。
/// CGEvent tap は HID レベルでインターセプトし、run loop mode に依存しないため確実に動作する。
///
/// **tap はメニューを開くたびに作り、閉じたら破棄する。** macOS 27.3 は、無効にした tap でも
/// 残っているだけで「キーボードとマウスにアクセス中」とメニューバーに表示し続ける
final class MenuKeyTap {
    private let create: () -> CFMachPort?
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    /// - Parameter create: tap を作る。権限が無ければ nil を返す
    init(create: @escaping () -> CFMachPort? = MenuKeyTap.createTap) {
        self.create = create
    }

    deinit { close() }

    /// キー入力の受け取りを始める（サブメニューを開いたときなど、すでに始めていれば何もしない）
    func open() {
        guard tap == nil else { return }
        guard let tap = create() else {
            DebugLog.shared.record(.snippetKeyTap(created: false))
            return
        }
        DebugLog.shared.record(.snippetKeyTap(created: true))
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        self.tap = tap
        self.source = source
    }

    /// 受け取りをやめて、tap を破棄する
    func close() {
        guard let tap = tap else { return }
        if let source = source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        CFMachPortInvalidate(tap)
        self.tap = nil
        source = nil
    }

    /// 矢印キーに変えるキーと、送る内容。
    /// NSMenu は characters でナビゲーションを判断するため、keyCode と文字の両方が要る
    /// - Returns: 変えないなら nil。⌘・⌥・⌃ が押されていれば変えない（⇧ は H/J/K/L として扱う）
    static func arrowKey(forKeyCode keyCode: Int64, flags: CGEventFlags) -> (keyCode: Int64, character: UniChar)? {
        guard flags.isDisjoint(with: [.maskCommand, .maskAlternate, .maskControl]) else { return nil }
        switch keyCode {
        case 4: return (123, 0xF702)  // h/H → Left
        case 38: return (125, 0xF701)  // j/J → Down
        case 40: return (126, 0xF700)  // k/K → Up
        case 37: return (124, 0xF703)  // l/L → Right
        default: return nil
        }
    }

    private static func createTap() -> CFMachPort? {
        return CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(1 << CGEventType.keyDown.rawValue),
            callback: { _, type, event, _ -> Unmanaged<CGEvent>? in
                // 受け取ったイベントをそのまま返すときは所有権を増やさない（passRetained だと毎回リークする）
                guard type == .keyDown,
                      let arrow = MenuKeyTap.arrowKey(forKeyCode: event.getIntegerValueField(.keyboardEventKeycode),
                                                      flags: event.flags) else { return Unmanaged.passUnretained(event) }
                event.setIntegerValueField(.keyboardEventKeycode, value: arrow.keyCode)
                // Shift フラグを除去して純粋な矢印キーとして送出する
                event.flags = event.flags.subtracting(.maskShift)
                var characters = [arrow.character]
                event.keyboardSetUnicodeString(stringLength: 1, unicodeString: &characters)
                return Unmanaged.passUnretained(event)
            },
            userInfo: nil
        )
    }
}
