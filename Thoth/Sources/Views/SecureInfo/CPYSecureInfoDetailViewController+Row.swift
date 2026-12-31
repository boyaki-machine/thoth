//
//  CPYSecureInfoDetailViewController+Row.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

// MARK: - Periodic refresh
//
// TOTP のコード更新と、平文表示の期限切れ確認を 1 本のタイマーで兼ねる。
extension CPYSecureInfoDetailViewController {

    /// 「コピーしました」を出しておく秒数
    static let copiedLabelDuration: TimeInterval = 1.5

    /// TOTP 行があるか、平文表示中の行があるときだけタイマーを動かす。
    /// **履歴側の平文表示も条件に含める。** 含めないと、履歴だけを 👁 で開いたときに
    /// タイマーが回らず 30 秒の自動再マスクが働かない
    func startRefreshTimerIfNeeded() {
        stopTOTPTimer()
        guard fieldRows.contains(where: {
            $0.field.isTOTP || $0.isRevealed || $0.hasRevealedHistoryValue
        }) else { return }
        // NSWindow は通常の RunLoop で動くため .common モードに追加すれば安定して発火する
        let timer = Timer(timeInterval: Self.refreshInterval, repeats: true) { [weak self] _ in
            self?.refreshPeriodically()
        }
        RunLoop.main.add(timer, forMode: .common)
        totpTimer = timer
    }

    func stopTOTPTimer() {
        totpTimer?.invalidate()
        totpTimer = nil
    }

    private func refreshPeriodically() {
        refreshTOTPRows()
        expireRevealedValues()
    }

    /// 期限を過ぎた平文表示を伏せ字へ戻す（現在値と、展開中の履歴の両方）
    /// - Returns: 戻した数
    @discardableResult
    func expireRevealedValues(now: Date = Date()) -> Int {
        let expiredRows = fieldRows.filter { $0.hideRevealedValueIfExpired(now: now) }.count
        let expiredHistory = fieldRows.reduce(0) { $0 + $1.hideExpiredHistoryValues(now: now) }
        let expired = expiredRows + expiredHistory
        if expired > 0 { startRefreshTimerIfNeeded() }
        return expired
    }

    /// TOTP 行のコードと残り秒数を現在時刻で描き直す
    func refreshTOTPRows() {
        for row in fieldRows where row.field.isTOTP {
            guard let params = TOTPService.parse(row.field.value) else {
                row.updateTOTPDisplay(code: nil, remainingSeconds: 0)
                continue
            }
            row.updateTOTPDisplay(code: totpService.code(for: params),
                                  remainingSeconds: totpService.remainingSeconds(for: params),
                                  period: params.period)
        }
    }

    // MARK: - Actions

    /// 値をコピーする。履歴に残さないよう必ず秘匿マーカー付きで書き込み、
    /// 一定時間後（その間に別のコピーが無ければ）自動でクリアする
    func copyValue(of field: SecureMenuItem.Field) {
        guard let value = copyableValue(of: field) else {
            NSSound.beep()
            return
        }
        AppEnvironment.current.pasteService.copyConcealedToPasteboard(with: value)
        AppEnvironment.current.pasteService.scheduleConcealedClear()
        showCopiedLabel()
    }

    /// 過去の値をコピーする。現在値と同じく秘匿マーカー付きで書き込み、
    /// 一定時間後に自動でクリアする（クリップボード履歴にも残さない）
    func copyHistoryValue(_ entry: SecureMenuItem.FieldHistoryEntry) {
        AppEnvironment.current.pasteService.copyConcealedToPasteboard(with: entry.value)
        AppEnvironment.current.pasteService.scheduleConcealedClear()
        showCopiedLabel()
    }

    // MARK: - Copied label

    /// コピーできたことを短く知らせる。⌘1–9 はボタンを押さないので、
    /// 何も変わらないと効いたのか分からない
    private func showCopiedLabel() {
        copiedLabelTimer?.invalidate()
        copiedLabel.isHidden = false
        let timer = Timer(timeInterval: Self.copiedLabelDuration, repeats: false) { [weak self] _ in
            self?.hideCopiedLabel()
        }
        RunLoop.main.add(timer, forMode: .common)
        copiedLabelTimer = timer
    }

    func hideCopiedLabel() {
        copiedLabelTimer?.invalidate()
        copiedLabelTimer = nil
        copiedLabel.isHidden = true
    }

    // MARK: - Shortcuts

    /// 番号の行をコピーする（⌘1–9）。番号は上から 1 始まり
    func copyRow(number: Int) {
        guard let row = fieldRows[safe: number - 1] else { NSSound.beep(); return }
        copyValue(of: row.field)
    }

    /// ⌘Y で表示を切り替える行（純粋関数のためユニットテスト可能）。
    /// 編集中の行が伏せ字を持つならその行、そうでなければ伏せ字を持つ最初の行
    static func revealTargetIndex(fields: [SecureMenuItem.Field], focusedIndex: Int?) -> Int? {
        func isMaskable(_ field: SecureMenuItem.Field) -> Bool {
            return field.isPassword && field.kind.allowsPasswordToggle
        }
        if let focusedIndex = focusedIndex, let field = fields[safe: focusedIndex], isMaskable(field) {
            return focusedIndex
        }
        return fields.firstIndex(where: isMaskable)
    }

    private var revealTargetRow: SecureFieldRowView? {
        let focused = focusedRow
        let index = Self.revealTargetIndex(fields: fieldRows.map { $0.field },
                                           focusedIndex: fieldRows.firstIndex { $0 === focused })
        return index.flatMap { fieldRows[safe: $0] }
    }

    func toggleRevealByShortcut() {
        guard let row = revealTargetRow else { NSSound.beep(); return }
        // 入力中のまま伏せ字へ戻すと、フィールドエディタが伏せ字を値として扱いうる。先に確定させる
        if row.isRevealed { view.window?.makeFirstResponder(nil) }
        row.toggleReveal()
    }

    /// ⌘ を押している間に出す札
    var shortcutHints: [ShortcutHint] {
        var hints = fieldRows.prefix(9).enumerated().map { index, row in
            ShortcutHint(row.copyButton, "⌘\(index + 1)")
        }
        if let row = revealTargetRow { hints.append(ShortcutHint(row.revealButton, "⌘Y")) }
        hints.append(ShortcutHint(addFieldButton, "⇧⌘N"))
        hints.append(ShortcutHint(generatePasswordButton, "⌘G"))
        hints.append(ShortcutHint(attachmentSection.attachButton, "⇧⌘A"))
        return hints
    }

    /// コピー対象の文字列。TOTP は secret ではなくその時点のコードを返す
    func copyableValue(of field: SecureMenuItem.Field) -> String? {
        guard field.isTOTP else { return field.value }
        guard let params = TOTPService.parse(field.value) else { return nil }
        return totpService.code(for: params)
    }

    func openURL(of field: SecureMenuItem.Field) {
        guard let url = Self.openableURL(from: field.value) else {
            NSSound.beep()
            return
        }
        NSWorkspace.shared.open(url)
    }

    /// ブラウザで開いてよい URL かを判定する（純粋関数のためユニットテスト可能）。
    ///
    /// **http / https だけを許可する。** インポートしたデータや打ち間違いに
    /// `file://` や独自スキームが入っていると、ボタン 1 つで意図しないファイルや
    /// アプリを開いてしまうため。ホスト名の無い URL も弾く
    static func openableURL(from value: String) -> URL? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else { return nil }
        return url
    }
}
