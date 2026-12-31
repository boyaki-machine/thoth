//
//  SecureExportFlow.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa
import UniformTypeIdentifiers

/// セキュア情報の書き出しの段取り（パスワード → 保存先 → 暗号化）。
/// セキュア情報ウィンドウと、環境設定で Secure Enclave での保護をオンにする前に使う
final class SecureExportFlow {

    private let window: () -> NSWindow?
    private let authenticates: Bool
    private let prepare: () -> Bool

    private var service: SecureMenuService { AppEnvironment.current.secureMenuService }
    /// 閉じられていないウィンドウ。閉じた後にシートを出すと、認証なしで画面が戻るおそれがある
    private var openWindow: NSWindow? {
        guard let window = window(), window.isVisible || window.isMiniaturized else { return nil }
        return window
    }

    /// - Parameters:
    ///   - authenticates: 書き出す直前に本人確認を通すか。認証済みでない画面から使うときは必ず true にする
    ///   - prepare: 書き出す直前に呼ぶ（打ちかけの内容の保存など）。false を返したら中止する
    init(window: @escaping () -> NSWindow?, authenticates: Bool, prepare: @escaping () -> Bool = { true }) {
        self.window = window
        self.authenticates = authenticates
        self.prepare = prepare
    }

    /// 暗号化ファイルの種類（拡張子 `.enc`）
    static var contentType: UTType {
        return UTType(filenameExtension: CryptoService.encryptedExtension) ?? .data
    }

    /// - Parameter completion: 書き出せたときに、完了の知らせの代わりに呼ぶ（続きの操作がある場合）
    func present(completion: (() -> Void)? = nil) {
        guard let window = openWindow else { return }
        SecureTransferPasswordPrompt(purpose: .export).present(for: window) { [weak self] password in
            self?.choosePlace(password: password, completion: completion)
        }
    }

    private func choosePlace(password: String, completion: (() -> Void)?) {
        guard let window = openWindow else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [Self.contentType]
        panel.nameFieldStringValue = SecureItemsTransfer.defaultFileName
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url, let self = self else { return }
            guard self.authenticates else { return self.export(to: url, password: password, completion: completion) }
            self.service.authenticate(reason: L10n.secureInfoAuthenticationReason) { [weak self] success in
                guard success, let self = self, let window = self.openWindow else { return }
                NSApp.activate(ignoringOtherApps: true)
                window.makeKeyAndOrderFront(nil)
                self.export(to: url, password: password, completion: completion)
            }
        }
    }

    private func export(to url: URL, password: String, completion: (() -> Void)?) {
        guard prepare() else { return }
        // パネルを開いている間に読めなくなった場合に備え、exportData 側で読めたことを確かめる
        do {
            let data = try SecureItemsTransfer.exportData(using: service)
            let attachmentCount = service.loadAllItems().attachments.count
            Self.runInBackground({
                try SecureItemsTransfer.writeOwnerOnly(SecureItemsTransfer.seal(data, password: password), to: url)
            }, completion: { [weak self] result in
                switch result {
                case .success:
                    if let completion = completion { return completion() }
                    var message = L10n.exportedSecureItems
                    if attachmentCount > 0 { message += "\n\n" + L10n.secureAttachmentsNotExportedFormat(attachmentCount) }
                    NSAlert.showNotice(message: L10n.exportSecureItems, informative: message,
                                       style: .informational, for: self?.openWindow)
                case .failure(let error):
                    self?.showError(error)
                }
            })
        } catch {
            showError(error)
        }
    }

    /// 鍵の導出と暗号化は時間がかかるので裏で行い、結果をメインスレッドへ返す
    static func runInBackground<Output>(_ work: @escaping () throws -> Output,
                                        completion: @escaping (Result<Output, Error>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result(catching: work)
            DispatchQueue.main.async { completion(result) }
        }
    }

    private func showError(_ error: Error) {
        NSAlert.showNotice(message: L10n.secureInfo, informative: error.localizedDescription, for: openWindow)
    }
}
