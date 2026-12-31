import Quick
import Nimble
import AppKit
@testable import Thoth

/// 暗号化・復号の画面。入力の規則、キー、実行から完了までを確かめる
class CryptoWindowSpec: QuickSpec {

    override class func spec() {
        formSpecs()
        keySpecs()
        windowSpecs()
    }

    // MARK: - Helpers

    /// 作業用フォルダと、ウィンドウに載せた画面を用意する
    private static func withWindow(_ body: (CPYCryptoViewController, URL) throws -> Void) rethrows {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let controller = CPYCryptoViewController()
        let window = NSWindow(contentViewController: controller)
        window.isReleasedWhenClosed = false
        window.styleMask = [.titled, .closable]
        controller.resetForm()
        try body(controller, folder)
    }

    private static func makeFile(_ name: String, in folder: URL) -> URL {
        let url = folder.appendingPathComponent(name)
        try? Data("sample".utf8).write(to: url)
        return url
    }

    // MARK: - Form

    private static func formSpecs() {
        describe("入力の規則") {
            let plain = URL(fileURLWithPath: "/x/memo.txt")
            let sealed = URL(fileURLWithPath: "/x/memo.txt.enc")

            it("選んだもの → 暗号化されたファイルなら復号、フォルダなら暗号化になる") {
                expect(CryptoForm.mode(for: sealed, isFolder: false, current: .encrypt, isChosenByUser: true)) == .decrypt
                expect(CryptoForm.mode(for: sealed, isFolder: true, current: .decrypt, isChosenByUser: true)) == .encrypt
                expect(CryptoForm.mode(for: URL(fileURLWithPath: "/x/A.ENC"), isFolder: false,
                                       current: .encrypt, isChosenByUser: false)) == .decrypt
            }

            it("ふつうのファイル → 自動で復号になっていたら戻し、自分で選んだ復号は残す") {
                expect(CryptoForm.mode(for: plain, isFolder: false, current: .decrypt, isChosenByUser: false)) == .encrypt
                expect(CryptoForm.mode(for: plain, isFolder: false, current: .decrypt, isChosenByUser: true)) == .decrypt
            }

            it("保存名の初期値 → 元のファイルと同じ名前にならない") {
                expect(CryptoForm.defaultOutputName(for: plain, mode: .encrypt)) == "memo.txt.enc"
                expect(CryptoForm.defaultOutputName(for: sealed, mode: .decrypt)) == "memo.txt"
                expect(CryptoForm.defaultOutputName(for: plain, mode: .decrypt)) == "decrypted-memo.txt"
                expect(CryptoForm.defaultOutputName(for: sealed, mode: .encrypt)) == "memo.txt.enc.enc"
            }

            it("処理の切り替え → 自分で書いた保存名は残し、初期値のままなら合わせて変える") {
                expect(CryptoForm.outputName(current: "memo.txt.enc", for: plain, from: .encrypt, to: .decrypt)) == "decrypted-memo.txt"
                expect(CryptoForm.outputName(current: "", for: plain, from: .decrypt, to: .encrypt)) == "memo.txt.enc"
                expect(CryptoForm.outputName(current: "mine", for: plain, from: .encrypt, to: .decrypt)) == "mine"
            }
        }
    }

    // MARK: - Keys

    private static func keySpecs() {
        describe("キー操作の判定") {
            func action(_ character: String, _ flags: NSEvent.ModifierFlags = .command,
                        mode: CryptoMode = .encrypt, finished: Bool = false) -> CryptoKeyAction? {
                return CryptoKeyAction.action(character: character, modifiers: flags, mode: mode, isFinished: finished)
            }

            it("⌘E・⌘D → 選んでいる処理なら実行し、もう一方なら切り替えるだけにする") {
                expect(action("e")) == .run
                expect(action("d")) == .switchMode(.decrypt)
                expect(action("d", mode: .decrypt)) == .run
                expect(action("e", mode: .decrypt)) == .switchMode(.encrypt)
            }

            it("完了の画面 → ⌘E で同じ処理を繰り返さず、⌘T も受けない") {
                expect(action("e", finished: true)) == .switchMode(.encrypt)
                expect(action("t", finished: true)) == nil
                expect(action("f", finished: true)) == .chooseFile
            }

            it("⌘ だけではない組み合わせ → 横取りしない") {
                expect(action("e", [])) == nil
                expect(action("e", [.command, .shift])) == nil
                expect(action("v")) == nil
            }
        }
    }

    // MARK: - Window

    private static func windowSpecs() {
        describe("画面") {
            it("必要な入力がそろうまで → 実行できない") {
                withWindow { controller, folder in
                    expect(controller.runButton.isEnabled) == false
                    controller.updateInput(url: makeFile("memo.txt", in: folder))
                    expect(controller.outputNameField.stringValue) == "memo.txt.enc"
                    expect(controller.runButton.isEnabled) == false
                    controller.passwordField.stringValue = "sample"
                    controller.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
                    expect(controller.runButton.isEnabled) == true
                }
            }

            it("暗号化が済む → 完了の画面に替わり、パスワードを残さず、復号のコマンドを出す") {
                withWindow { controller, folder in
                    let file = makeFile("memo.txt", in: folder)
                    controller.updateInput(url: file)
                    controller.passwordField.stringValue = "sample"
                    controller.runAction()
                    expect(controller.isRunning) == true
                    expect(controller.finishedURL?.lastPathComponent).toEventually(equal("memo.txt.enc"), timeout: .seconds(20))
                    expect(controller.passwordField.stringValue) == ""
                    expect(controller.formSections.allSatisfy { $0.isHidden }) == true
                    expect(controller.resultSections.contains { $0.isHidden }) == false
                    expect(controller.recoveryCommandField.stringValue).to(contain("openssl enc -d"))

                    controller.select(.decrypt)
                    expect(controller.finishedURL) == nil
                    expect(controller.mode) == .decrypt
                    expect(controller.inputURL) == nil
                }
            }

            it("同じ名前のファイルがある → 理由を出し、入力を残す") {
                withWindow { controller, folder in
                    _ = makeFile("memo.txt.enc", in: folder)
                    controller.updateInput(url: makeFile("memo.txt", in: folder))
                    controller.passwordField.stringValue = "sample"
                    controller.runAction()
                    expect(controller.isRunning).toEventually(beFalse(), timeout: .seconds(20))
                    expect(controller.statusLabel.stringValue) == L10n.cryptoErrorOutputExists
                    expect(controller.statusLabel.isHidden) == false
                    expect(controller.passwordField.stringValue) == "sample"
                }
            }

            it("2 つまとめてドロップ → 受け取らず、1 つだけと伝える") {
                withWindow { controller, folder in
                    let files = [makeFile("a.txt", in: folder), makeFile("b.txt", in: folder)]
                    expect(controller.dropView.accept(files)) == false
                    expect(controller.inputURL) == nil
                    expect(controller.statusLabel.stringValue) == L10n.cryptoDropMultiple
                    expect(controller.dropView.accept([files[1]])) == true
                    expect(controller.inputURL) == files[1]
                }
            }

            it("表示を切り替える → ウィンドウの高さが中身に合い、上端は動かない") {
                withWindow { controller, _ in
                    guard let window = controller.view.window else { return fail("ウィンドウがない") }
                    let before = window.frame
                    controller.showStatus("確認", isError: false)
                    expect(window.frame.height) > before.height
                    expect(window.frame.maxY) ≈ before.maxY
                    controller.showStatus("", isError: false)
                    expect(window.frame.height) ≈ before.height
                }
            }
        }
    }
}
