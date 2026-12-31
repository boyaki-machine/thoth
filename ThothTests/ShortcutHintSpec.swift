import Quick
import Nimble
import AppKit
@testable import Thoth

// MARK: - Shortcut Hint Tests
//
// ⌘ を押している間だけボタンへ重ねる札。
// 出す条件と置き場所は純粋関数なので、ウィンドウを表示せずに確かめる。

class ShortcutHintSpec: QuickSpec {

    override class func spec() {
        holdingSpecs()
        frameSpecs()
        badgeSpecs()
        commandedKeySpecs()
        secureInfoSpecs()
    }

    // MARK: - Modifier

    private static func holdingSpecs() {
        describe("札を出す修飾キー") {

            it("⌘ だけ、または ⇧⌘ で出す") {
                expect(ShortcutHintLayout.isHoldingCommand(.command)) == true
                expect(ShortcutHintLayout.isHoldingCommand([.command, .shift])) == true
                // Caps Lock が入っていても使える
                expect(ShortcutHintLayout.isHoldingCommand([.command, .capsLock])) == true
            }

            it("⌘ が無い、または ⌃・⌥ が混ざるときは出さない") {
                expect(ShortcutHintLayout.isHoldingCommand([])) == false
                expect(ShortcutHintLayout.isHoldingCommand(.shift)) == false
                expect(ShortcutHintLayout.isHoldingCommand([.command, .control])) == false
                expect(ShortcutHintLayout.isHoldingCommand([.command, .option])) == false
            }
        }
    }

    // MARK: - Frame

    private static func frameSpecs() {
        describe("札の位置") {
            let bounds = CGRect(x: 0, y: 0, width: 400, height: 300)
            let badge = CGSize(width: 30, height: 15)

            it("相手の下端の中央に重なる") {
                let target = CGRect(x: 100, y: 100, width: 80, height: 28)
                let frame = ShortcutHintLayout.badgeFrame(for: target, badgeSize: badge, in: bounds)
                expect(frame.midX) == target.midX
                expect(frame.intersects(target)) == true
                // 文字のある中央までは届かない
                expect(frame.maxY) < target.midY
            }

            it("縦に並ぶ行 → 行の内側の右端に出し、次の行にかぶらない") {
                let row = CGRect(x: 10, y: 100, width: 160, height: 30)
                let frame = ShortcutHintLayout.badgeFrame(for: row, badgeSize: badge, in: bounds, placement: .trailing)
                expect(row.contains(frame)) == true
                expect(frame.midY) == row.midY
                expect(frame.minX) > row.midX
            }

            it("ウィンドウの隅でもはみ出さない") {
                let corners = [CGRect(x: 0, y: 0, width: 20, height: 20), CGRect(x: 380, y: 0, width: 20, height: 20),
                               CGRect(x: 0, y: 280, width: 20, height: 20), CGRect(x: 380, y: 280, width: 20, height: 20)]
                for corner in corners {
                    let frame = ShortcutHintLayout.badgeFrame(for: corner, badgeSize: badge, in: bounds)
                    expect(bounds.contains(frame)) == true
                }
            }
        }
    }

    // MARK: - Badges

    private static func badgeSpecs() {
        describe("札を付ける相手") {

            it("隠れているボタンには付けない") {
                let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
                                      styleMask: .titled, backing: .buffered, defer: true)
                window.isReleasedWhenClosed = false
                let shown = NSButton(frame: NSRect(x: 20, y: 60, width: 80, height: 28))
                let hidden = NSButton(frame: NSRect(x: 120, y: 60, width: 80, height: 28))
                hidden.isHidden = true
                window.contentView?.addSubview(shown)
                window.contentView?.addSubview(hidden)

                let badges = ShortcutHintController.makeBadges(
                    for: [ShortcutHint(shown, "⌘N"), ShortcutHint(hidden, "⌘G")],
                    in: CGRect(origin: .zero, size: window.frame.size))
                expect(badges.map { $0.key }) == ["⌘N"]
            }
        }
    }

    // MARK: - Commanded key

    private final class ClickCounter: NSObject {
        var count = 0

        @objc func click() { count += 1 }
    }

    private static func commandedKeySpecs() {
        describe("⌘ を押したまま、札のキーを押す") {

            it("⌘⏎・⌘Esc だけを、⏎・Esc の札として読む") {
                expect(ShortcutHintController.commandedKey(keyCode: 36, modifiers: .command)) == "⏎"
                expect(ShortcutHintController.commandedKey(keyCode: 76, modifiers: .command)) == "⏎"
                expect(ShortcutHintController.commandedKey(keyCode: 53, modifiers: .command)) == "Esc"
                expect(ShortcutHintController.commandedKey(keyCode: 36, modifiers: [])) == nil
                expect(ShortcutHintController.commandedKey(keyCode: 36, modifiers: [.command, .shift])) == nil
                expect(ShortcutHintController.commandedKey(keyCode: 45, modifiers: .command)) == nil
            }

            it("札のあるボタンが押される。使えない・隠れているボタンは押さない") {
                let counter = ClickCounter()
                let button = NSButton(title: "", target: counter, action: #selector(ClickCounter.click))
                let hints = ShortcutHintController { [ShortcutHint(button, "⏎")] }
                expect(hints.performCommandedKey(keyCode: 36, modifiers: .command)) == true
                expect(counter.count) == 1
                expect(hints.performCommandedKey(keyCode: 53, modifiers: .command)) == false
                button.isEnabled = false
                expect(hints.performCommandedKey(keyCode: 36, modifiers: .command)) == false
                button.isEnabled = true
                button.isHidden = true
                expect(hints.performCommandedKey(keyCode: 36, modifiers: .command)) == false
                expect(counter.count) == 1
            }

            it("⏎ の主ボタン → ⌘⏎ でも押される。使えないときは押されない") {
                let counter = ClickCounter()
                let button = PrimaryActionButton()
                button.keyEquivalent = "\r"
                button.target = counter
                button.action = #selector(ClickCounter.click)
                guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
                                                   windowNumber: 0, context: nil, characters: "\r",
                                                   charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)
                else { return fail("キー入力を作れない") }
                expect(button.performKeyEquivalent(with: event)) == true
                expect(counter.count) == 1
                button.isEnabled = false
                _ = button.performKeyEquivalent(with: event)
                expect(counter.count) == 1
            }

            it("パスワード生成で ⌘⏎ → 作り直される") {
                let controller = CPYPasswordGeneratorViewController()
                _ = controller.view
                controller.passwordField.stringValue = "before"
                let hints = ShortcutHintController { controller.shortcutHints }
                expect(hints.performCommandedKey(keyCode: 36, modifiers: .command)) == true
                expect(controller.passwordField.stringValue).toEventuallyNot(equal("before"))
            }
        }
    }

    // MARK: - Secure info

    private static func secureInfoSpecs() {
        describe("セキュア情報の札") {

            func makeDetail(_ fields: [SecureMenuItem.Field]) -> CPYSecureInfoDetailViewController {
                let detail = CPYSecureInfoDetailViewController()
                _ = detail.view
                detail.show(item: SecureMenuItem(title: "T", fields: fields))
                return detail
            }

            it("行の番号は 9 まで、表示切替は最初の伏せ字の行に付く") {
                var fields = (1...11).map { SecureMenuItem.Field(label: "F\($0)", value: "v") }
                fields[4] = SecureMenuItem.Field(label: "PW", value: "v", isPassword: true)
                let detail = makeDetail(fields)
                let hints = detail.shortcutHints
                expect(hints.map { $0.key }) == (1...9).map { "⌘\($0)" } + ["⌘Y", "⇧⌘N", "⌘G", "⇧⌘A"]
                expect(hints.first { $0.key == "⌘Y" }?.view) === detail.fieldRows[4].revealButton
            }

            it("⌘Y の相手は、編集中の行が伏せ字ならその行になる") {
                typealias Detail = CPYSecureInfoDetailViewController
                let fields = [SecureMenuItem.Field(label: "ID", value: "a"),
                              SecureMenuItem.Field(label: "PW1", value: "b", isPassword: true),
                              SecureMenuItem.Field(label: "PW2", value: "c", isPassword: true)]
                expect(Detail.revealTargetIndex(fields: fields, focusedIndex: nil)) == 1
                expect(Detail.revealTargetIndex(fields: fields, focusedIndex: 2)) == 2
                // 伏せ字を持たない行を編集中なら、最初の伏せ字
                expect(Detail.revealTargetIndex(fields: fields, focusedIndex: 0)) == 1
                expect(Detail.revealTargetIndex(fields: [fields[0]], focusedIndex: 0)) == nil
                expect(Detail.revealTargetIndex(fields: [], focusedIndex: nil)) == nil
            }
        }
    }
}
