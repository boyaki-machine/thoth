import Cocoa
import Nimble
import Quick
@testable import Thoth

/// 回復キーを見せる・入力してもらうシートと、保護の設定のアラート
class RecoveryKeyPromptSpec: QuickSpec {

    override class func spec() {
        displaySpecs()
        entrySpecs()
    }

    private static func type(_ text: String, into prompt: RecoveryKeyEntryPrompt) {
        prompt.field.stringValue = text
        prompt.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
    }

    // MARK: - Display

    private static func displaySpecs() {
        describe("回復キーを見せるシート") {

            it("回復キーの全体が見えていて、画面共有には写らない") {
                let key = RecoveryKey()
                let prompt = RecoveryKeyDisplayPrompt(recoveryKey: key)
                prompt.alert.layout()
                expect(prompt.keyLabel.stringValue) == key.text
                expect(prompt.alert.window.sharingType) == NSWindow.SharingType.none
                let needed = prompt.keyLabel.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: prompt.keyLabel.frame.width,
                                                                              height: .greatestFiniteMagnitude)) ?? .zero
                expect(prompt.keyLabel.frame.height) >= needed.height - 1
            }

            // クリップボードの履歴に残さない印を付ける
            it("コピーした回復キーは、秘匿の印が付き、読み取れる形で入る") {
                let pasteboard = NSPasteboard.general
                let saved = pasteboard.string(forType: .string)
                defer {
                    pasteboard.clearContents()
                    if let saved = saved { pasteboard.setString(saved, forType: .string) }
                }
                let key = RecoveryKey()
                let prompt = RecoveryKeyDisplayPrompt(recoveryKey: key)
                prompt.copyButton.performClick(nil)
                expect(pasteboard.string(forType: .string).flatMap { try? RecoveryKey(parsing: $0) }) == key
                expect(pasteboard.types?.contains(Constants.Pasteboard.concealedType)) == true
            }
        }
    }

    // MARK: - Entry

    private static func entrySpecs() {
        describe("回復キーを入力するシート") {

            it("読み取れる回復キーを入れるまで進めない") {
                let prompt = RecoveryKeyEntryPrompt(purpose: .confirm)
                expect(prompt.alert.buttons.first?.isEnabled) == false
                let text = RecoveryKey().text
                type(String(text.dropLast()), into: prompt)
                expect(prompt.alert.buttons.first?.isEnabled) == false
                // 入力の途中では、まだ間違いとは言わない
                expect(prompt.problemLabel.stringValue.trimmingCharacters(in: .whitespaces)) == ""
                type(text, into: prompt)
                expect(prompt.alert.buttons.first?.isEnabled) == true
            }

            it("文字数がそろったのに読み取れなければ、打ち間違いを知らせる") {
                let prompt = RecoveryKeyEntryPrompt(purpose: .recover)
                type("1000-0000-0000-0000-0000-0000-0000-0000-8328", into: prompt)
                expect(prompt.problemLabel.stringValue) == L10n.vaultRecoveryKeyMistyped
                expect(prompt.alert.buttons.first?.isEnabled) == false
            }

            it("前の入力が違っていたら、その旨を伝える") {
                expect(RecoveryKeyEntryPrompt(purpose: .check, failedBefore: true).problemLabel.stringValue) == L10n.vaultRecoveryKeyMismatch
            }

            it("用途ごとに説明が違う") {
                let texts = [RecoveryKeyEntryPrompt.Purpose.confirm, .check, .recover].map {
                    RecoveryKeyEntryPrompt(purpose: $0).alert.informativeText
                }
                expect(Set(texts).count) == 3
            }
        }
    }
}
