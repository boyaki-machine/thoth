import Cocoa
import Quick
import Nimble
@testable import Thoth

// 書き出しの暗号化と、パスワードの入力シートのテスト（SecureItemsTransferSpec から呼ぶ）
extension SecureItemsTransferSpec {

    // MARK: - Encryption

    static func encryptionSpecs() {
        describe("書き出しの暗号化") {

            let password = "correct horse battery"
            let secret = "otpauth://totp/AWS:alice?secret=JBSWY3DPEHPK3PXP"
            let items = [SecureMenuItem(itemID: "i1", title: "AWS", fields: [
                SecureMenuItem.Field(fieldID: "f1", label: "TOTP", value: secret, kind: .totp)
            ])]

            it("暗号化したファイルに平文が残らず、同じパスワードで元に戻る") {
                guard let plain = try? Transfer.encode(items: items, cryptoPassword: "pw"),
                      let sealed = try? Transfer.seal(plain, password: password) else { return fail("seal failed") }
                for word in ["JBSWY3DPEHPK3PXP", "AWS", "items"] {
                    expect(sealed.range(of: Data(word.utf8))) == nil
                }
                expect(Transfer.requiresPassword(sealed)) == true

                let parsed = (try? Transfer.open(sealed, password: password)).flatMap { try? Transfer.parseImport($0) }
                expect(parsed?.items) == items
                expect(parsed?.cryptoPassword) == "pw"
            }

            it("パスワードが違えば開けない") {
                guard let sealed = try? Transfer.seal(Data("{}".utf8), password: password) else { return fail("seal failed") }
                expect { try Transfer.open(sealed, password: "correct horse batterY") }.to(throwError())
            }

            // v1.6.6 以前に書き出した平文の JSON を取り込めなくしない
            it("平文の JSON はパスワードを求めない") {
                expect(Transfer.requiresPassword(Data("{\"version\":2,\"items\":[]}".utf8))) == false
                expect(Transfer.requiresPassword(Data())) == false
            }

            // Thoth が無くても自分の情報を取り出せること（README の復旧手順そのもの）
            it("openssl コマンドだけで元の JSON に戻せる") {
                let directory = FileManager.default.temporaryDirectory
                    .appendingPathComponent("thoth-transfer-\(UUID().uuidString)", isDirectory: true)
                try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                defer { try? FileManager.default.removeItem(at: directory) }
                let url = directory.appendingPathComponent(Transfer.defaultFileName)
                let output = directory.appendingPathComponent("restored.json")
                guard let plain = try? Transfer.encode(items: items, cryptoPassword: nil),
                      let sealed = try? Transfer.seal(plain, password: password) else { return fail("seal failed") }
                expect { try Transfer.writeOwnerOnly(sealed, to: url) }.notTo(throwError())

                let command = CryptoService.opensslDecryptCommand(encryptedPath: url.path, outputName: output.path,
                                                                  isFolder: false)
                    .replacingOccurrences(of: "pass:PASSWORD", with: "'pass:\(password)'")
                expect(CPYUtilities.runCommand("/bin/sh", ["-c", command]).status) == 0
                expect(try? Data(contentsOf: output)) == plain
            }
        }

        describe("書き出しのパスワードの確認") {

            it("12 文字未満は短いと判定する") {
                expect(Transfer.passwordProblem("", confirmation: "")) == .tooShort
                expect(Transfer.passwordProblem("12345678901", confirmation: "12345678901")) == .tooShort
                expect(Transfer.passwordProblem("123456789012", confirmation: "123456789012")) == nil
            }

            it("確認の入力と違えば一致しないと判定する") {
                expect(Transfer.passwordProblem("123456789012", confirmation: "")) == .mismatch
                expect(Transfer.passwordProblem("123456789012", confirmation: "123456789012 ")) == .mismatch
            }

            // 見た目の 1 文字を 1 文字と数える（結合絵文字で長さを水増しさせない）
            it("結合絵文字は 1 文字と数える") {
                let family = String(repeating: "👨‍👩‍👧‍👦", count: 3)
                expect(Transfer.passwordProblem(family, confirmation: family)) == .tooShort
            }
        }
    }

    // MARK: - Password prompt

    static func passwordPromptSpecs() {
        describe("パスワードの入力シート") {

            func type(_ password: String, _ confirmation: String, into prompt: SecureTransferPasswordPrompt) {
                prompt.passwordField.stringValue = password
                prompt.confirmationField.stringValue = confirmation
                prompt.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
            }

            it("書き出しでは、使えるパスワードが 2 回そろうまで実行できない") {
                let prompt = SecureTransferPasswordPrompt(purpose: .export)
                expect(prompt.alert.buttons.first?.isEnabled) == false

                type("123456789012", "12345678901", into: prompt)
                expect(prompt.alert.buttons.first?.isEnabled) == false
                expect(prompt.problemLabel.stringValue) == L10n.secureItemsPasswordMismatch

                type("123456789012", "123456789012", into: prompt)
                expect(prompt.alert.buttons.first?.isEnabled) == true
                expect(prompt.problemLabel.stringValue.trimmingCharacters(in: .whitespaces)) == ""
            }

            // 取り込みは、書き出した側の決まり（文字数）に縛られずに開けること
            it("取り込みでは、1 文字でも入れれば実行できる") {
                let prompt = SecureTransferPasswordPrompt(purpose: .import(failedBefore: false))
                expect(prompt.alert.buttons.first?.isEnabled) == false
                type("a", "", into: prompt)
                expect(prompt.alert.buttons.first?.isEnabled) == true
            }

            it("開けなかった後は、その旨を伝える") {
                let first = SecureTransferPasswordPrompt(purpose: .import(failedBefore: false))
                let second = SecureTransferPasswordPrompt(purpose: .import(failedBefore: true))
                expect(first.alert.informativeText) == L10n.secureItemsImportPassword
                expect(second.alert.informativeText) == L10n.secureItemsImportPasswordFailed
            }

            it("パスワード生成のボタンは書き出しにだけ出て、生成の画面をシートに重ねる") {
                let prompt = SecureTransferPasswordPrompt(purpose: .export)
                let window = prompt.alert.window
                expect(prompt.generateButton.isDescendant(of: prompt.alert.accessoryView ?? NSView())) == true
                expect(SecureTransferPasswordPrompt(purpose: .import(failedBefore: false)).generateButton.superview) == nil

                // 表示していないウィンドウには、シートが重ならない
                prompt.alert.layout()
                window.orderFront(nil)
                defer { window.orderOut(nil) }
                prompt.generateButton.performClick(nil)
                expect(window.sheets.count).toEventually(equal(1))
                let generator = window.sheets.first?.contentViewController as? CPYPasswordGeneratorViewController
                expect(generator?.passwordField.stringValue).toEventuallyNot(beEmpty())
                // 閉じると元のシートに戻り、入力欄は変えない
                generator?.cancelOperation(nil)
                expect(window.sheets).toEventually(beEmpty())
                expect(prompt.passwordField.stringValue) == ""
            }

            it("入力欄と説明がシートの幅に収まる") {
                let prompt = SecureTransferPasswordPrompt(purpose: .export)
                prompt.alert.layout()
                guard let accessory = prompt.alert.accessoryView else { return fail("accessory view missing") }
                accessory.layoutSubtreeIfNeeded()
                for view in [prompt.passwordField, prompt.confirmationField, prompt.problemLabel, prompt.generateButton] {
                    expect(view.frame.height) > 0
                    // ラベルの frame には描画用の余白が含まれるので、配置に使う枠で比べる
                    let frame = view.alignmentRect(forFrame: view.frame)
                    expect(accessory.bounds.insetBy(dx: -1, dy: -1).contains(frame))
                        .to(beTrue(), description: "\(frame) in \(accessory.bounds)")
                }
            }
        }
    }
}
