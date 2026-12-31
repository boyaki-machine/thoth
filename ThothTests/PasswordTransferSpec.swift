import Quick
import Nimble
import AppKit
@testable import Thoth

/// パスワード生成・指紋パスワード管理の画面と、ほかの Mac への受け渡しを確かめる
class PasswordTransferSpec: QuickSpec {

    private static let sample = "Sample-Pass-0000"

    override class func spec() {
        keySpecs()
        autoHideSpecs()
        generatorSpecs()
        managerSpecs()
        romanInputSpecs()
    }

    // MARK: - Helpers

    private static func resignActive() {
        NotificationCenter.default.post(name: NSApplication.didResignActiveNotification, object: NSApp)
    }

    private static func withWindow<Controller: NSViewController>(_ controller: Controller, _ body: (Controller) -> Void) {
        let window = NSWindow(contentViewController: controller)
        window.isReleasedWhenClosed = false
        body(controller)
        window.contentViewController = nil
    }

    // MARK: - Keys

    private static func keySpecs() {
        describe("キー操作の判定") {
            it("パスワード生成 → ⌘C でコピー、⌘K で渡す。⌘ が無ければ横取りしない") {
                expect(PasswordGeneratorKeyAction.action(character: "c", modifiers: .command)) == .copy
                expect(PasswordGeneratorKeyAction.action(character: "k", modifiers: .command)) == .transfer
                expect(PasswordGeneratorKeyAction.action(character: "c", modifiers: [])) == nil
                expect(PasswordGeneratorKeyAction.action(character: "k", modifiers: [.command, .shift])) == nil
            }

            it("指紋パスワード管理 → ⌘Y・⌘G・⌘K・⌘R。⌘C・⌘V は入力欄に譲る") {
                expect(FingerprintPasswordKeyAction.action(character: "y", modifiers: .command)) == .toggleReveal
                expect(FingerprintPasswordKeyAction.action(character: "g", modifiers: .command)) == .generate
                expect(FingerprintPasswordKeyAction.action(character: "k", modifiers: .command)) == .transfer
                expect(FingerprintPasswordKeyAction.action(character: "r", modifiers: .command)) == .receive
                expect(FingerprintPasswordKeyAction.action(character: "c", modifiers: .command)) == nil
                expect(FingerprintPasswordKeyAction.action(character: "v", modifiers: .command)) == nil
                expect(FingerprintPasswordKeyAction.action(character: "y", modifiers: [])) == nil
            }
        }
    }

    // MARK: - Auto Hide

    private static func autoHideSpecs() {
        describe("出しっぱなしの防止") {
            it("時間が過ぎる → 1 度だけ知らせて止まる") {
                var count = 0
                let timer = AutoHideTimer { count += 1 }
                timer.start(after: 0.05)
                expect(count).toEventually(equal(1))
                expect(timer.isRunning) == false
                resignActive()
                expect(count) == 1
            }

            it("止めたあと → 時間が過ぎても、非アクティブになっても知らせない") {
                var count = 0
                let timer = AutoHideTimer { count += 1 }
                timer.start(after: 0.05)
                timer.stop()
                resignActive()
                expect(count).toAlways(equal(0), until: .milliseconds(150))
            }
        }
    }

    // MARK: - Generator

    private static func generatorSpecs() {
        describe("パスワード生成") {
            it("開いた直後 → QR コードは出さず、パスワードは選択してコピーできない") {
                withWindow(CPYPasswordGeneratorViewController()) { controller in
                    controller.passwordField.stringValue = sample
                    expect(controller.transferView.isShowingCode) == false
                    expect(controller.transferView.isHidden) == true
                    expect(controller.passwordField.isSelectable) == false
                }
            }

            it("「ほかの Mac に渡す…」を押す → QR コードを出し、非アクティブになると画像ごと消す") {
                withWindow(CPYPasswordGeneratorViewController()) { controller in
                    controller.passwordField.stringValue = sample
                    controller.toggleTransfer()
                    expect(controller.transferView.isShowingCode) == true
                    expect(controller.transferButton.isHidden) == true
                    resignActive()
                    expect(controller.transferView.isShowingCode) == false
                    expect(controller.transferView.isHidden) == true
                    expect(controller.transferButton.isHidden) == false
                }
            }
        }
    }

    // MARK: - Manager

    private static func managerSpecs() {
        describe("指紋パスワード管理") {
            it("認証の前 → 表示・受け渡し・登録のどれもできない") {
                withWindow(CPYCryptoPasswordManagerViewController()) { controller in
                    expect(controller.saveButton.isEnabled) == false
                    expect(controller.revealButton.isEnabled) == false
                    controller.toggleTransfer()
                    expect(controller.transferView.isShowingCode) == false
                }
            }

            it("認証が済む → 伏せ字で出し、平文の欄には値を持たない") {
                withWindow(CPYCryptoPasswordManagerViewController()) { controller in
                    controller.unlock(password: sample)
                    expect(controller.isRevealed) == false
                    expect(controller.password) == sample
                    expect(controller.plainField.stringValue) == ""
                    expect(controller.plainField.isHidden) == true
                    expect(controller.transferView.isShowingCode) == false
                    expect(controller.saveButton.isEnabled) == true
                }
            }

            it("平文にする → 非アクティブになると伏せ字へ戻り、書き換えた値は残る") {
                withWindow(CPYCryptoPasswordManagerViewController()) { controller in
                    controller.unlock(password: sample)
                    controller.setRevealed(true)
                    expect(controller.plainField.stringValue) == sample
                    controller.plainField.stringValue = "changed"
                    resignActive()
                    expect(controller.isRevealed) == false
                    expect(controller.password) == "changed"
                    expect(controller.plainField.stringValue) == ""
                }
            }

            it("平文にした長いパスワード → 欄が 3 行まで伸びる") {
                withWindow(CPYCryptoPasswordManagerViewController()) { controller in
                    func height(_ length: Int) -> CGFloat {
                        controller.setRevealed(false)
                        controller.unlock(password: String(repeating: "a", count: length))
                        controller.setRevealed(true)
                        controller.view.layoutSubtreeIfNeeded()
                        return controller.plainField.frame.height
                    }
                    expect(height(16)) < 30
                    expect(height(60)) > height(16)
                    expect(height(1_000)) < 60
                }
            }

            it("未登録 → 渡すことも登録することもできない") {
                withWindow(CPYCryptoPasswordManagerViewController()) { controller in
                    controller.unlock(password: "")
                    expect(controller.saveButton.isEnabled) == false
                    controller.toggleTransfer()
                    expect(controller.transferView.isShowingCode) == false
                }
            }

            it("QR コードに入らない長さ → 理由を出す") {
                withWindow(CPYCryptoPasswordManagerViewController()) { controller in
                    controller.unlock(password: String(repeating: "a", count: 5_000))
                    controller.toggleTransfer()
                    expect(controller.transferView.isShowingCode) == false
                    expect(controller.statusLabel.stringValue) == L10n.transferTooLong
                }
            }

            it("QR コードを出したまま欄を空にする → QR コードも消える") {
                withWindow(CPYCryptoPasswordManagerViewController()) { controller in
                    controller.unlock(password: sample)
                    controller.toggleTransfer()
                    expect(controller.transferCard.isHidden) == true
                    controller.maskedField.stringValue = ""
                    controller.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
                    expect(controller.transferView.isShowingCode) == false
                    expect(controller.transferCard.isHidden) == false
                }
            }

            it("受け取る → 伏せ字のまま欄に入り、保存していないことを案内する") {
                withWindow(CPYCryptoPasswordManagerViewController()) { controller in
                    controller.unlock(password: "")
                    controller.receive(sample)
                    expect(controller.password) == sample
                    expect(controller.isRevealed) == false
                    expect(controller.receivedRow.isHidden) == false
                }
            }
        }
    }

    // MARK: - Roman input

    /// 欄に入ったときに、実際に使われるフィールドエディタの制限を返す
    private static func inputLocales(of field: NSTextField, in window: NSWindow) -> [String]? {
        window.makeFirstResponder(field)
        return (field.currentEditor() as? NSTextView)?.allowedInputSourceLocales
    }

    private static func romanInputSpecs() {
        describe("半角しか入れない欄") {
            let roman = [NSAllRomanInputSourcesLocaleIdentifier]

            it("入ると英字入力だけになり、ふつうの欄へ移ると制限が消える") {
                let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 100),
                                      styleMask: .titled, backing: .buffered, defer: true)
                window.isReleasedWhenClosed = false
                let limited = NSTextField(frame: NSRect(x: 0, y: 0, width: 100, height: 22))
                let free = NSTextField(frame: NSRect(x: 0, y: 40, width: 100, height: 22))
                [limited, free].forEach { window.contentView?.addSubview($0) }
                limited.limitToRomanInput()
                expect(inputLocales(of: limited, in: window)) == roman
                expect(inputLocales(of: free, in: window)) == nil
            }

            it("平文にした指紋パスワードの欄 → 英字入力だけになる") {
                withWindow(CPYCryptoPasswordManagerViewController()) { controller in
                    controller.unlock(password: sample)
                    controller.setRevealed(true)
                    guard let window = controller.view.window else { return fail("ウィンドウがない") }
                    expect(inputLocales(of: controller.plainField, in: window)) == roman
                }
            }

            it("セキュア情報の値 → URL とパスワードを制限し、テキストとメモでは日本語も打てる") {
                func locales(_ kind: SecureMenuItem.Field.Kind, isPassword: Bool = false) -> [String]? {
                    let row = SecureFieldRowView(field: .init(label: "a", value: "b", isPassword: isPassword, kind: kind))
                    row.toggleReveal()
                    return (row.valueField.cell as? NSTextFieldCell)?.allowedInputSourceLocales
                }
                expect(locales(.url)) == roman
                expect(locales(.plain, isPassword: true)) == roman
                expect(locales(.plain)) == nil
                expect(SecureFieldRowView.takesRomanInputOnly(.init(label: "a", value: "b", isPassword: true, kind: .note))) == false
            }

            // 編集できない欄に制限を掛けたり、入力中のまま編集できなくしたりすると、
            // macOS が制限を解かず、ほかの欄でも日本語を打てなくなる
            it("伏せ字のあいだ → 制限を掛けない") {
                let row = SecureFieldRowView(field: .init(label: "a", value: "b", isPassword: true))
                let cell = row.valueField.cell as? NSTextFieldCell
                expect(cell?.allowedInputSourceLocales) == nil
                row.toggleReveal()
                expect(cell?.allowedInputSourceLocales) == roman
                row.hideRevealedValue()
                expect(cell?.allowedInputSourceLocales) == nil
            }

            it("入力中に伏せ字へ戻す → 編集できるうちに入力を終え、打った値は残る") {
                let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 100),
                                      styleMask: .titled, backing: .buffered, defer: true)
                window.isReleasedWhenClosed = false
                let row = SecureFieldRowView(field: .init(label: "a", value: "b", isPassword: true))
                window.contentView?.addSubview(row)
                row.toggleReveal()
                window.makeFirstResponder(row.valueField)
                guard let editor = row.valueField.currentEditor() as? NSTextView else { return fail("入力欄に入れない") }
                editor.insertText("Sample-0000", replacementRange: NSRange(location: 0, length: 1))

                var wasEditableAtEnd: [Bool] = []
                row.onEditingEnded = { wasEditableAtEnd.append($0.valueField.isEditable) }
                row.hideRevealedValue()

                expect(wasEditableAtEnd) == [true]
                expect(row.valueField.currentEditor()) == nil
                expect(row.field.value) == "Sample-0000"
                expect(row.valueField.stringValue) == SecureFieldRowView.maskedPlaceholder
            }
        }
    }
}
