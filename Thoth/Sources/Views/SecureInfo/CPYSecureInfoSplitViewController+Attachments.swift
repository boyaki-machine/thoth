//
//  CPYSecureInfoSplitViewController+Attachments.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa
import UniformTypeIdentifiers

// MARK: - Attachments
//
// 添付ファイルの出し入れ。暗号化と保存は裏で 1 つずつ行い、終わったものから、
// 入力中の内容とは別に保存する（打ちかけの値を途中で確定させないため）。
//
// 使わなくなった本体はすぐには消さない。取り消し（⌘Z）で戻せるように、
// ウィンドウを閉じるときにまとめて macOS のゴミ箱へ移す
extension CPYSecureInfoSplitViewController {

    private var service: SecureMenuService { AppEnvironment.current.secureMenuService }

    func connectAttachmentActions() {
        detailViewController.pendingAttachments = { [weak self] in self?.pendingAttachments ?? [] }
        detailViewController.isAttachmentAvailable = { field in
            field.attachment.map { SecureAttachmentStore.current.contains($0.fileID) } ?? false
        }
        detailViewController.onFilesDropped = { [weak self] in self?.attachFiles($0) }
        let section = detailViewController.attachmentSection
        section.onAttach = { [weak self] in self?.presentAttachPanel() }
        section.onDownloadAll = { [weak self] in self?.presentDownloadAll() }
        section.onDismissFailure = { [weak self] id in
            self?.pendingAttachments.removeAll { $0.id == id }
            self?.refreshAttachments()
        }
        section.configureRow = { [weak self] row in self?.connect(row) }
    }

    private func connect(_ row: SecureAttachmentRowView) {
        row.onRenamed = { [weak self] field, name in
            self?.editor.updateField(fieldID: field.fieldID, label: name)
        }
        row.onNoteEdited = { [weak self] field, note in
            guard let self = self,
                  var attachment = self.editor.draft?.fields.first(where: { $0.fieldID == field.fieldID })?.attachment else { return }
            attachment.note = note
            self.editor.updateField(fieldID: field.fieldID, value: attachment.value)
            self.scheduleFallbackCommit()
        }
        row.onEditingEnded = { [weak self] in
            guard let self = self, self.commitIfNeeded() else { return }
            self.refreshAttachments()
        }
        row.onDownload = { [weak self] in self?.presentDownload(of: $0) }
        row.onReplace = { [weak self] in self?.presentReplacePanel(for: $0) }
        row.onRevealInFinder = { field in
            guard let attachment = field.attachment else { return }
            NSWorkspace.shared.activateFileViewerSelecting([SecureAttachmentStore.current.url(for: attachment.fileID)])
        }
        row.onDelete = { [weak self] in self?.removeField($0) }
        row.makeDragItem = { SecureAttachmentPromise.provider(for: $0) }
    }

    var isSavingAttachments: Bool { pendingAttachments.contains { $0.failure == nil } }

    func refreshAttachments() {
        detailViewController.showAttachments(of: editor.draft)
    }

    // MARK: - Attach

    func presentAttachPanel() {
        guard !editor.isReadOnly, editor.draft != nil, let window = view.window else { NSSound.beep(); return }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.prompt = L10n.secureAttachmentAttach
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK else { return }
            self?.attachFiles(panel.urls)
        }
    }

    private func presentReplacePanel(for field: SecureMenuItem.Field) {
        guard !editor.isReadOnly, let window = view.window else { NSSound.beep(); return }
        let panel = NSOpenPanel()
        panel.prompt = L10n.secureAttachmentAttach
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            self?.attachFiles([url], replacing: field.fieldID)
        }
    }

    /// 選択中のアイテムに添付する。1 つが失敗しても、ほかのファイルは続ける
    /// - Parameter fieldID: 中身を差し替える添付ファイル。新しく足すなら nil
    func attachFiles(_ urls: [URL], replacing fieldID: String? = nil) {
        guard !editor.isReadOnly, let itemID = editor.draft?.itemID, !urls.isEmpty else { NSSound.beep(); return }
        guard let password = service.ensureAttachmentPassword() else {
            return showCommitFailure(informative: L10n.secureInfoSaveFailed)
        }
        let store = SecureAttachmentStore.current
        for url in urls {
            let pending = SecureAttachmentSectionView.Pending(id: UUID(), itemID: itemID, name: url.lastPathComponent)
            pendingAttachments.append(pending)
            attachmentQueue.addOperation { [weak self] in
                let result = Result { try autoreleasepool { try store.save(SecureAttachmentStore.readOriginal(url), password: password) } }
                DispatchQueue.main.async {
                    guard let self = self else {
                        if case .success(let file) = result { store.delete([file.fileID]) }
                        return
                    }
                    self.finishAttaching(pending, result: result, store: store, replacing: fieldID)
                }
            }
        }
        refreshAttachments()
    }

    private func finishAttaching(_ pending: SecureAttachmentSectionView.Pending, result: Result<SecureAttachment, Error>,
                                 store: SecureAttachmentStore, replacing fieldID: String?) {
        let index = pendingAttachments.firstIndex { $0.id == pending.id }
        switch result {
        case .success(let file):
            // 閉じられた後なら index が無い
            guard let index = index, saveAttachment(file, name: pending.name, itemID: pending.itemID, replacing: fieldID) else {
                // 読み直して確かめられなかっただけのおそれもあるので、完全には消さない
                store.moveToTrash([file.fileID])
                if let index = index { pendingAttachments[index].failure = L10n.secureAttachmentNotSaved }
                break
            }
            pendingAttachments.remove(at: index)
        case .failure(let error):
            index.map { pendingAttachments[$0].failure = error.localizedDescription }
        }
        refreshAttachments()
        if !isSavingAttachments { writeAttachmentIndexIfNeeded(editor.items) }
    }

    /// 本体を保存した後に、アイテムへ付ける
    private func saveAttachment(_ file: SecureAttachment, name: String, itemID: String, replacing fieldID: String?) -> Bool {
        guard !editor.isReadOnly, var item = editor.items.first(where: { $0.itemID == itemID }) else { return false }
        var file = file
        let field: SecureMenuItem.Field
        if let fieldID = fieldID {
            // 差し替える相手が、保存している間に削除されていたら付けない
            guard let index = item.fields.firstIndex(where: { $0.fieldID == fieldID }),
                  let current = item.fields[index].attachment else { return false }
            file.note = current.note
            field = item.fields[index].updating(label: name, value: file.value)
            item.fields[index] = field
        } else {
            field = SecureMenuItem.Field(fileName: name, attachment: file)
            item.fields.append(field)
        }
        pushUndoSnapshot(action: .attach)
        return performLocalChange {
            guard service.save(item), let saved = service.loadAllItems().first(where: { $0.itemID == itemID }),
                  saved.fields.contains(where: { $0.fieldID == field.fieldID && $0.value == field.value }) else { return false }
            editor.applySaved(saved, fieldID: field.fieldID)
            noteSeenAttachments()
            listViewController.refreshRow(itemID: itemID)
            return true
        }
    }

    // MARK: - Download

    /// 取り出す先の初期値。指定しないと、前に開いた場所（設定で選んだ保存先など）になる
    static var downloadsFolder: URL? {
        return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
    }

    private func presentDownload(of field: SecureMenuItem.Field) {
        guard let attachment = field.attachment, let window = view.window else { return }
        let panel = NSSavePanel()
        panel.directoryURL = Self.downloadsFolder
        panel.nameFieldStringValue = SecureAttachmentStore.safeName(field.label)
        panel.message = L10n.secureAttachmentsPlaintextNote
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            self?.download([(attachment, url)])
        }
    }

    private func presentDownloadAll() {
        guard let fields = editor.draft?.attachmentFields, let window = view.window else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = Self.downloadsFolder
        panel.message = L10n.secureAttachmentsPlaintextNote
        panel.prompt = L10n.secureAttachmentSaveHere
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let folder = panel.url else { return }
            self?.download(Self.destinations(for: fields, in: folder))
        }
    }

    /// 取り出す先を決める。もともとあるファイルは上書きせず、番号を付けて分ける
    static func destinations(for fields: [SecureMenuItem.Field], in folder: URL) -> [(attachment: SecureAttachment, url: URL)] {
        let existing = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        var used = Set(existing.map { $0.precomposedStringWithCanonicalMapping.lowercased() })
        return fields.compactMap { field in
            field.attachment.map { ($0, folder.appendingPathComponent(SecureAttachmentStore.uniqueName(for: field.label, used: &used))) }
        }
    }

    private func download(_ files: [(attachment: SecureAttachment, url: URL)]) {
        guard let window = view.window else { return }
        let store = SecureAttachmentStore.current
        let progress = ProgressSheet()
        progress.show(L10n.secureAttachmentsDownloading, on: window)
        SecureExportFlow.runInBackground({ () -> [Error] in
            files.compactMap { file in
                do {
                    try autoreleasepool { try SecureItemsTransfer.writeOwnerOnly(store.open(file.attachment), to: file.url) }
                    return nil
                } catch {
                    return error
                }
            }
        }, completion: { [weak self] result in
            progress.hide()
            guard case .success(let errors) = result, let error = errors.first else { return }
            NSAlert.showNotice(message: L10n.secureAttachmentsDownloadFailedFormat(errors.count),
                               informative: error.localizedDescription, for: self?.openWindow)
        })
    }

    // MARK: - Settings

    func presentSettings() {
        guard !editor.isReadOnly, commitIfNeeded() else { NSSound.beep(); return }
        // 裏で保存している間に保存先やパスワードを変えると、食い違ったファイルができる
        guard !isSavingAttachments else {
            return NSAlert.showNotice(message: L10n.secureInfoSettings, informative: L10n.secureAttachmentsBusy, for: view.window)
        }
        let settings = SecureInfoSettingsViewController(host: .init(
            items: { [weak self] in self?.editor.items ?? [] },
            usedFileIDs: { [weak self] in self.map { $0.seenAttachmentFileIDs.union($0.editor.items.attachmentFileIDs) } ?? [] },
            applyPassword: { [weak self] in self?.applyAttachmentPassword($0, items: $1) ?? false },
            onFolderChanged: { [weak self] in
                guard let self = self else { return }
                self.writtenAttachmentIndex = nil
                self.writeAttachmentIndexIfNeeded(self.editor.items)
                self.refreshAttachments()
            }))
        presentAsSheet(settings)
    }

    /// 新しいパスワードと、暗号化し直したファイルを指すアイテムを保存する
    func applyAttachmentPassword(_ password: String, items: [SecureMenuItem]) -> Bool {
        // 暗号化している間に、閉じられたり、ほかの操作で内容が変わったりしていたら、上書きしない
        guard !editor.isReadOnly, service.loadAllItems() == editor.items, editor.items.map(\.itemID) == items.map(\.itemID) else {
            return false
        }
        let saved = performLocalChange { service.save(items, attachmentPassword: password) }
        // 前のファイルを指す控えには戻せない。読み直しと一緒に取り消しの世代も捨てる
        reloadItems()
        writtenAttachmentIndex = nil
        writeAttachmentIndexIfNeeded(editor.items)
        return saved
    }

    // MARK: - Clean up

    func noteSeenAttachments() {
        seenAttachmentFileIDs.formUnion(editor.items.attachmentFileIDs)
        if writtenAttachmentIndex == nil { writtenAttachmentIndex = try? SecureAttachmentStore.indexData(of: editor.items) }
    }

    /// ウィンドウを閉じるときの後始末。開いている間に使われなくなった本体を、ゴミ箱へ移す
    func finishAttachments() {
        attachmentQueue.cancelAllOperations()
        pendingAttachments = []
        defer {
            seenAttachmentFileIDs = []
            writtenAttachmentIndex = nil
        }
        guard !editor.isReadOnly, !seenAttachmentFileIDs.isEmpty else { return }
        // 保存されている内容を読めたときだけ片付ける。読めないのに「使われていない」とみなさない
        guard let items = service.loadUserData().userData?.items else { return }
        SecureAttachmentStore.current.moveToTrash(seenAttachmentFileIDs.subtracting(items.attachmentFileIDs))
        writeAttachmentIndexIfNeeded(items)
    }

    /// 添付ファイルの一覧が変わっていたら書き直す
    func writeAttachmentIndexIfNeeded(_ items: [SecureMenuItem]) {
        guard let data = try? SecureAttachmentStore.indexData(of: items), data != writtenAttachmentIndex,
              let password = service.attachmentPassword() else { return }
        writtenAttachmentIndex = data
        let store = SecureAttachmentStore.current
        attachmentQueue.addOperation {
            // 一覧は控えなので、書けなくても添付ファイルは開ける
            do { try store.writeIndex(of: items, password: password) } catch {
                NSLog("[SecureAttachmentStore] writeIndex: failed (code \((error as NSError).code))")
            }
        }
    }
}

// MARK: - NSWindowDelegate

extension CPYSecureInfoSplitViewController: NSWindowDelegate {

    /// 添付ファイルを保存している間に閉じると、残りが黙って取りやめになるので止める
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard isSavingAttachments, !isClosingForSecurity else { return true }
        if sender.isVisible {
            NSAlert.showNotice(message: L10n.secureAttachments, informative: L10n.secureAttachmentsBusyClosing, for: sender)
        }
        return false
    }
}

// MARK: - Drag out

/// ドラッグで取り出すときの受け渡し。落とした先が決まってから復号して書く
final class SecureAttachmentPromise: NSObject, NSFilePromiseProviderDelegate {

    private let attachment: SecureAttachment
    private let fileName: String
    private let store: SecureAttachmentStore
    private let queue = OperationQueue()

    init(attachment: SecureAttachment, fileName: String, store: SecureAttachmentStore) {
        self.attachment = attachment
        self.fileName = fileName
        self.store = store
    }

    static func provider(for field: SecureMenuItem.Field) -> NSFilePromiseProvider? {
        guard let attachment = field.attachment else { return nil }
        let promise = SecureAttachmentPromise(attachment: attachment, fileName: SecureAttachmentStore.safeName(field.label),
                                              store: .current)
        let type = UTType(filenameExtension: (field.label as NSString).pathExtension) ?? .data
        let provider = NSFilePromiseProvider(fileType: type.identifier, delegate: promise)
        // delegate は弱い参照なので、渡し終わるまで持たせておく
        provider.userInfo = promise
        return provider
    }

    func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider, fileNameForType fileType: String) -> String {
        return fileName
    }

    func operationQueue(for filePromiseProvider: NSFilePromiseProvider) -> OperationQueue { queue }

    func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider, writePromiseTo url: URL,
                             completionHandler: @escaping (Error?) -> Void) {
        do {
            try SecureItemsTransfer.writeOwnerOnly(store.open(attachment), to: url)
            completionHandler(nil)
        } catch {
            completionHandler(error)
        }
    }
}
