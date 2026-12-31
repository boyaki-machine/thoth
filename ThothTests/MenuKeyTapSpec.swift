import Quick
import Nimble
import AppKit
@testable import Thoth

/// スニペットメニューの h/j/k/l のスペック。
/// macOS 27.3 は、tap が残っているだけで「キーボードとマウスにアクセス中」と表示し続ける。
/// メニューを閉じたら tap が破棄されることを固定する。実際のキー入力は受け取らない
class MenuKeyTapSpec: QuickSpec {
    override class func spec() {
        var ports = [CFMachPort]()
        var validPorts: Int { ports.filter { CFMachPortIsValid($0) }.count }
        var manager: MenuManager!

        beforeEach {
            ports = []
            manager = MenuManager(menuKeyTap: MenuKeyTap(create: {
                let port = CFMachPortCreate(nil, nil, nil, nil)
                if let port = port { ports.append(port) }
                return port
            }))
        }
        afterEach { ports.forEach { CFMachPortInvalidate($0) } }

        describe("キー入力の受け取り") {
            it("起動しただけ → 受け取らない") {
                manager.setup()
                expect(ports).to(beEmpty())
                manager.statusItem.map { NSStatusBar.system.removeStatusItem($0) }
            }
            it("メニューを開く → 受け取り、閉じる → 破棄する。次に開けばまた受け取る") {
                let menu = NSMenu()
                manager.menuWillOpen(menu)
                expect(validPorts) == 1
                manager.menuDidClose(menu)
                expect(validPorts) == 0
                manager.menuWillOpen(menu)
                expect(validPorts) == 1
                manager.menuDidClose(menu)
                expect(validPorts) == 0
            }
            it("サブメニューの開閉 → 親が開いている間は 1 つのまま受け取り続ける") {
                let parent = NSMenu(), child = NSMenu()
                manager.menuWillOpen(parent)
                manager.menuWillOpen(child)
                expect(ports).to(haveCount(1))
                manager.menuDidClose(child)
                expect(validPorts) == 1
                manager.menuDidClose(parent)
                expect(validPorts) == 0
            }
            it("閉じた通知が足りないままメニューの表示が終わった → それでも破棄する") {
                manager.menuWillOpen(NSMenu())
                manager.menuWillOpen(NSMenu())
                manager.menuTrackingDidEnd()
                expect(validPorts) == 0
            }
            it("権限が無くて作れない → 次に開いたときに作り直す") {
                var allowed = false
                let tap = MenuKeyTap(create: {
                    guard allowed, let port = CFMachPortCreate(nil, nil, nil, nil) else { return nil }
                    ports.append(port)
                    return port
                })
                tap.open()
                tap.close()
                allowed = true
                tap.open()
                expect(validPorts) == 1
                tap.close()
                expect(validPorts) == 0
            }
        }

        describe("矢印キーへの変換") {
            it("h/j/k/l → 左下上右。⇧ があっても変える") {
                let expected: [Int64: Int64] = [4: 123, 38: 125, 40: 126, 37: 124]
                for (key, arrow) in expected {
                    expect(MenuKeyTap.arrowKey(forKeyCode: key, flags: [])?.keyCode) == arrow
                    expect(MenuKeyTap.arrowKey(forKeyCode: key, flags: .maskShift)?.keyCode) == arrow
                }
            }
            it("⌘・⌥・⌃ との組み合わせ、ほかのキー → 変えない") {
                for flags in [CGEventFlags.maskCommand, .maskAlternate, .maskControl] {
                    expect(MenuKeyTap.arrowKey(forKeyCode: 38, flags: flags)?.keyCode) == nil
                }
                expect(MenuKeyTap.arrowKey(forKeyCode: 0, flags: [])?.keyCode) == nil
            }
        }
    }
}
