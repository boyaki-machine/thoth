//
//  SecureInfoSettingsViewController.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// セキュア情報ウィンドウの設定。添付ファイルの保存先とパスワード。
///
/// パスワードを見せるので、認証なしで開ける環境設定には置かない。見た目は環境設定の部品でそろえる
final class SecureInfoSettingsViewController: PreferencePaneViewController {

    /// ウィンドウ側に任せること
    struct Host {
        let items: () -> [SecureMenuItem]
        /// 取り消しで戻せるものも含めて、使っている本体
        let usedFileIDs: () -> Set<String>
        let applyPassword: (_ password: String, _ items: [SecureMenuItem]) -> Bool
        let onFolderChanged: () -> Void
    }

    private let host: Host
    let folderButton = NSButton()
    let defaultFolderButton = NSButton()
    let revealFolderButton = NSButton()
    let passwordField = NSTextField(labelWithString: "")
    let showPasswordButton = NSButton()
    let copyPasswordButton = NSButton()
    let changePasswordButton = NSButton()
    let closeButton = NSButton()

    private let progress = ProgressSheet()
    private lazy var autoHide = AutoHideTimer { [weak self] in self?.setPasswordVisible(false) }
    private(set) var isPasswordVisible = false
    private var password: String?

    init(host: Host) {
        self.host = host
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - View Lifecycle

    override func viewWillAppear() {
        super.viewWillAppear()
        // 画面共有・画面収録に、パスワードを映さない
        view.window?.sharingType = .none
    }

    override func viewDidDisappear() {
        super.viewDidDisappear()
        setPasswordVisible(false)
        password = nil
    }

    override func cancelOperation(_ sender: Any?) { dismiss(self) }

    /// 画面ロックなどで、開いている確認も含めて閉じる
    func closeForSecurity() {
        while let window = view.window, let sheet = window.attachedSheet { window.endSheet(sheet, returnCode: .cancel) }
        dismiss(self)
    }

    // MARK: - Layout

    override func buildContent() {
        password = AppEnvironment.current.secureMenuService.attachmentPassword()
        configureButtons()
        let title = NSTextField(labelWithString: L10n.secureInfoSettings)
        title.font = .boldSystemFont(ofSize: 15)
        addFullWidth(title)
        stack.setCustomSpacing(14, after: title)

        let store = SecureAttachmentStore.current
        let attachments = host.items().attachments
        let size = ByteCountFormatter.string(fromByteCount: Int64(attachments.map(\.size).reduce(0, +)), countStyle: .file)
        defaultFolderButton.isHidden = store.isDefault
        revealFolderButton.isEnabled = store.folderExists
        addSection(L10n.secureAttachments, rows: [
            PreferenceRowView(title: L10n.secureAttachmentFolder, note: Self.folderNote(for: store),
                              controls: [defaultFolderButton, folderButton]),
            PreferenceRowView(title: L10n.secureAttachmentsStored, note: L10n.secureAttachmentsSummaryFormat(attachments.count, size),
                              controls: [revealFolderButton])
        ])
        addSection(L10n.secureAttachmentPasswordSection, rows: [
            PreferenceRowView(title: L10n.secureItemsPassword, controls: [passwordField, showPasswordButton, copyPasswordButton]),
            PreferenceRowView(title: L10n.secureAttachmentPasswordChange, note: L10n.secureAttachmentPasswordChangeNote,
                              controls: [changePasswordButton])
        ])
        addNote(password == nil ? L10n.secureAttachmentPasswordNone : L10n.secureAttachmentPasswordNote)

        let spacer = NSView()
        let footer = NSStackView(views: [spacer, closeButton])
        addFullWidth(footer)
        setPasswordVisible(false)
        preferredContentSize = NSSize(width: Layout.width, height: stack.fittingSize.height + Layout.padding * 2)
    }

    /// 保存先の表示（純粋関数ではないが、副作用は無い）。見つからないときは、その場で気づけるようにする
    private static func folderNote(for store: SecureAttachmentStore) -> String {
        let path = (store.folder.path as NSString).abbreviatingWithTildeInPath
        return store.isDefault || store.folderExists ? path : "⚠ \(L10n.secureAttachmentFolderNotFound)\n\(path)"
    }

    private func configureButtons() {
        for (button, title, action) in [
            (folderButton, L10n.secureAttachmentChange, #selector(chooseFolder)),
            (defaultFolderButton, L10n.secureAttachmentUseDefaultFolder, #selector(useDefaultFolder)),
            (revealFolderButton, L10n.secureAttachmentShowInFinder, #selector(revealFolder)),
            (changePasswordButton, L10n.secureAttachmentChange, #selector(changePassword)),
            (closeButton, L10n.close, #selector(closeTapped))
        ] {
            button.title = title
            button.bezelStyle = .rounded
            button.target = self
            button.action = action
        }
        closeButton.keyEquivalent = "\r"
        for (button, symbol, title, action) in [
            (showPasswordButton, "eye", L10n.secureInfoRevealValue, #selector(togglePassword)),
            (copyPasswordButton, "doc.on.doc", L10n.secureInfoCopyValue, #selector(copyPassword))
        ] {
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
            button.toolTip = title
            button.isBordered = false
            button.contentTintColor = .secondaryLabelColor
            button.target = self
            button.action = action
            button.isEnabled = password != nil
        }
        // 選択してコピーすると秘匿マーカーが付かず、履歴に残るため、選択させない
        passwordField.isSelectable = false
        passwordField.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        passwordField.lineBreakMode = .byTruncatingMiddle
        passwordField.widthAnchor.constraint(lessThanOrEqualToConstant: 300).isActive = true
    }

    /// 設定が変わった後に、画面を組み立て直す
    private func rebuild() {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        buildContent()
    }

    // MARK: - Password

    private func setPasswordVisible(_ isVisible: Bool) {
        isPasswordVisible = isVisible && password != nil
        passwordField.stringValue = password.map { isPasswordVisible ? $0 : String(repeating: "•", count: 16) } ?? "—"
        showPasswordButton.image = NSImage(systemSymbolName: isPasswordVisible ? "eye.slash" : "eye",
                                           accessibilityDescription: L10n.secureInfoRevealValue)
        if isPasswordVisible { autoHide.start() } else { autoHide.stop() }
    }

    @objc func togglePassword() { setPasswordVisible(!isPasswordVisible) }

    @objc private func copyPassword() {
        guard let password = password else { return }
        AppEnvironment.current.pasteService.copyConcealedToPasteboard(with: password)
        AppEnvironment.current.pasteService.scheduleConcealedClear()
    }

    @objc private func changePassword() {
        guard let window = view.window else { return }
        let count = host.items().attachments.count
        SecureTransferPasswordPrompt(purpose: .attachments(count: count)).present(for: window) { [weak self] password in
            self?.reencrypt(password: password)
        }
    }

    private func reencrypt(password: String) {
        guard let window = view.window else { return }
        let store = SecureAttachmentStore.current
        let items = host.items()
        progress.show(L10n.secureAttachmentsReencrypting, on: window)
        SecureExportFlow.runInBackground({ try store.reencrypt(items, password: password) }, completion: { [weak self] result in
            self?.progress.hide()
            switch result {
            case .success(let output):
                guard let self = self else { return store.delete(output.created) }
                self.finishReencryption(output, password: password, store: store)
            case .failure(let error):
                self?.showNotice(error.localizedDescription)
            }
        })
    }

    private func finishReencryption(_ output: SecureAttachmentStore.Reencryption, password: String, store: SecureAttachmentStore) {
        let isSaved = host.applyPassword(password, output.items)
        // 保存されている内容を読めないときは、どちらのファイルも消さない
        if let used = AppEnvironment.current.secureMenuService.loadUserData().userData?.items.attachmentFileIDs {
            store.delete((isSaved ? output.replaced : output.created).subtracting(used))
        }
        rebuild()
        if !isSaved {
            showNotice(L10n.secureInfoSaveFailed)
        } else if output.skipped > 0 {
            showNotice(L10n.secureAttachmentsReencryptSkippedFormat(output.skipped))
        }
    }

    // MARK: - Folder

    @objc private func revealFolder() {
        NSWorkspace.shared.activateFileViewerSelecting([SecureAttachmentStore.current.folder])
    }

    @objc private func chooseFolder() {
        guard let window = view.window else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.message = L10n.secureAttachmentFolderChooseFormat(SecureAttachmentStore.folderName)
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            self?.confirmMove(to: SecureAttachmentStore(folder: SecureAttachmentStore.folder(inChosen: url)))
        }
    }

    @objc private func useDefaultFolder() {
        confirmMove(to: SecureAttachmentStore(folder: SecureAttachmentStore.defaultFolder))
    }

    /// 保存先を変えるときに確かめること（純粋関数の材料）
    struct MovePlan: Equatable {
        /// 今の保存先にある、使っているファイルの数
        let movable: Int
        /// 新しい保存先に既にある、使っているファイルの数（別の Mac から写してきた場合など）
        let alreadyThere: Int
        let isSynced: Bool

        var needsConfirmation: Bool { movable > 0 || isSynced }
        /// 移さずに切り替えても、開けるファイルがあるか
        var offersSwitchOnly: Bool { movable > 0 && alreadyThere > 0 }
    }

    private func confirmMove(to destination: SecureAttachmentStore) {
        let current = SecureAttachmentStore.current
        guard let window = view.window, destination.folder.standardizedFileURL != current.folder.standardizedFileURL else { return }
        let fileIDs = host.usedFileIDs()
        let plan = MovePlan(movable: fileIDs.filter(current.contains).count, alreadyThere: fileIDs.filter(destination.contains).count,
                            isSynced: SecureAttachmentStore.isSynced(destination.folder))
        guard plan.needsConfirmation else { return move(fileIDs, from: current, to: destination) }

        let alert = NSAlert()
        alert.messageText = L10n.secureAttachmentFolderChange
        alert.informativeText = [plan.movable > 0 ? L10n.secureAttachmentFolderMoveFormat(plan.movable) : nil,
                                 plan.isSynced ? L10n.secureAttachmentFolderSynced : nil].compactMap { $0 }.joined(separator: "\n\n")
        alert.addButton(withTitle: plan.movable > 0 ? L10n.secureAttachmentFolderMove : L10n.secureAttachmentFolderUse)
        alert.addButton(withTitle: L10n.cancel)
        if plan.offersSwitchOnly { alert.addButton(withTitle: L10n.secureAttachmentFolderSwitchOnly) }
        alert.beginSheetModal(for: window) { [weak self] response in
            switch response {
            case .alertFirstButtonReturn: self?.move(fileIDs, from: current, to: destination)
            case .alertThirdButtonReturn: self?.move([], from: current, to: destination)
            default: break
            }
        }
    }

    private func move(_ fileIDs: Set<String>, from current: SecureAttachmentStore, to destination: SecureAttachmentStore) {
        guard let window = view.window else { return }
        progress.show(L10n.secureAttachmentsMoving, on: window)
        SecureExportFlow.runInBackground({ try current.copyFiles(fileIDs, to: destination) }, completion: { [weak self] result in
            self?.progress.hide()
            switch result {
            case .success(let missing):
                // 切り替えてから元を消す。逆にすると、途中で止まったときに見つからなくなる
                SecureAttachmentStore.setCurrent(destination)
                current.delete(fileIDs.filter(destination.contains))
                if !fileIDs.isEmpty { current.removeFolderIfUnused() }
                self?.host.onFolderChanged()
                self?.rebuild()
                if missing > 0 { self?.showNotice(L10n.secureAttachmentsMoveMissingFormat(missing)) }
            case .failure(let error):
                self?.showNotice(error.localizedDescription)
            }
        })
    }

    // MARK: - Helpers

    @objc private func closeTapped() { dismiss(self) }

    private func showNotice(_ text: String) {
        guard let window = view.window, window.isVisible else { return }
        NSAlert.showNotice(message: L10n.secureInfoSettings, informative: text, for: window)
    }
}
