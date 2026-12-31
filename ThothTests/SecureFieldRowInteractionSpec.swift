import Quick
import Nimble
import AppKit
@testable import Thoth

// MARK: - Secure Field Row Interaction Tests
//
// フィールド行の「触り方」に関する部分。
// 並べ替えの掴み手の出し入れと、⋯ / 右クリックで出るメニューの構成を固定する。

class SecureFieldRowInteractionSpec: QuickSpec {

    private typealias Row = SecureFieldRowView

    override class func spec() {
        dragHandleSpecs()
        layoutSpecs()
        totpSpecs()
        contextMenuSpecs()
        secretNoteSpecs()
    }

    // MARK: - Secret note

    private static func secretNoteSpecs() {
        describe("秘密のメモ") {

            func makeRow() -> Row {
                return Row(field: SecureMenuItem.Field(label: "Key", value: "line1\nline2", isPassword: true, kind: .secretNote))
            }

            it("ふだんは伏せ字で編集できず、表示すると改行ごと編集できる") {
                let row = makeRow()
                expect(row.revealButton.superview is NSStackView) == true
                expect(row.noteTextView.string) == Row.maskedPlaceholder
                expect(row.noteTextView.isEditable) == false
                row.toggleReveal()
                expect(row.noteTextView.string) == "line1\nline2"
                expect(row.noteTextView.isEditable) == true
                row.hideRevealedValue()
                expect(row.noteTextView.string) == Row.maskedPlaceholder
            }

            it("伏せ字の間に届いた変更の通知で、伏せ字を値として書き戻さない") {
                var edited: [String] = []
                let row = makeRow()
                row.onValueEdited = { edited.append($1) }
                row.textDidChange(Notification(name: NSText.didChangeNotification, object: row.noteTextView))
                expect(edited).to(beEmpty())
                row.toggleReveal()
                row.noteTextView.string = "changed"
                row.textDidChange(Notification(name: NSText.didChangeNotification, object: row.noteTextView))
                expect(edited) == ["changed"]
            }

            it("伏せ字へ戻すと、それまでの打鍵の取り消しを捨てる") {
                let row = makeRow()
                row.toggleReveal()
                row.noteUndoManager.registerUndo(withTarget: row) { _ in }
                expect(row.noteUndoManager.canUndo) == true
                row.hideRevealedValue()
                expect(row.noteUndoManager.canUndo) == false
            }
        }
    }

    // MARK: - Drag handle

    private static func dragHandleSpecs() {
        describe("並べ替えの掴み手") {

            it("マウスが乗ると現れ、離れると隠れる") {
                let row = Row(field: SecureMenuItem.Field(label: "ID", value: "a"))
                expect(row.dragHandle.alphaValue) == 0
                row.setHovered(true)
                expect(row.dragHandle.alphaValue) == 1
                row.setHovered(false)
                expect(row.dragHandle.alphaValue) == 0
            }

            it("読み取り専用では組み立てない") {
                let row = Row(field: SecureMenuItem.Field(label: "ID", value: "a"), isReadOnly: true)
                expect(row.dragHandle.superview) == nil
            }
        }
    }

    // MARK: - Layout

    private static func layoutSpecs() {
        describe("行の配置") {

            func laidOutRow(_ field: SecureMenuItem.Field, width: CGFloat = 460) -> Row {
                let row = Row(field: field)
                row.widthAnchor.constraint(equalToConstant: width).isActive = true
                row.layoutSubtreeIfNeeded()
                row.frame.size = row.fittingSize
                row.layoutSubtreeIfNeeded()
                return row
            }

            func frame(of view: NSView, in row: Row) -> CGRect {
                return view.convert(view.bounds, to: row)
            }

            it("掴み手・ラベル・値・ボタンが重ならず、行からはみ出さない") {
                let row = laidOutRow(SecureMenuItem.Field(label: "とても長いラベルの名前です", isPassword: true,
                                                          longValue: true))
                let frames = [row.dragHandle, row.labelField, row.valueField, row.revealButton,
                              row.copyButton, row.moreButton].map { frame(of: $0, in: row) }
                for (left, right) in zip(frames, frames.dropFirst()) {
                    expect(left.maxX) <= right.minX
                }
                for item in frames { expect(row.bounds.contains(item)) == true }
            }

            // 値が短いときにボタンが値のほうへ寄ると、行ごとに位置がばらついて狙いにくい
            it("値の長さや種別によらず、ボタンが右端にそろう") {
                let fields = [SecureMenuItem.Field(label: "ID", value: "a"),
                              SecureMenuItem.Field(label: "PW", value: "a", isPassword: true),
                              SecureMenuItem.Field(label: "T", value: "x", kind: .totp),
                              SecureMenuItem.Field(label: "M", value: "a", kind: .note)]
                let detail = CPYSecureInfoDetailViewController()
                let window = NSWindow(contentViewController: detail)
                window.isReleasedWhenClosed = false
                window.setContentSize(NSSize(width: 540, height: 480))
                detail.show(item: SecureMenuItem(title: "A", fields: fields))
                window.layoutIfNeeded()
                for row in detail.fieldRows {
                    expect(frame(of: row.moreButton, in: row).maxX)
                        .to(beCloseTo(row.bounds.maxX - Row.Layout.trailingInset, within: 0.5))
                }
            }

            // 👁 を押した瞬間にボタンが動くと、続けて押したときに別のボタンを押してしまう
            it("値を表示してもボタンの位置が変わらない") {
                let row = laidOutRow(SecureMenuItem.Field(label: "PW", isPassword: true, longValue: true))
                let before = frame(of: row.copyButton, in: row)
                row.toggleReveal()
                row.layoutSubtreeIfNeeded()
                expect(row.revealNoteLabel.isHidden) == false
                expect(frame(of: row.copyButton, in: row)) == before
            }

            it("ワンタイムパスワードは、コード・棒・残り秒数が重ならずに並ぶ") {
                let row = laidOutRow(SecureMenuItem.Field(label: "TOTP", value: "x", kind: .totp))
                row.updateTOTPDisplay(code: "123456", remainingSeconds: 18, period: 30)
                row.layoutSubtreeIfNeeded()
                let frames = [row.valueField, row.totpProgressView, row.totpRemainingLabel, row.copyButton]
                    .map { frame(of: $0, in: row) }
                for (left, right) in zip(frames, frames.dropFirst()) {
                    expect(left.maxX) <= right.minX
                }
            }
        }
    }

    // MARK: - TOTP

    private static func totpSpecs() {
        describe("ワンタイムパスワードの残り時間") {

            it("残り時間の棒は 0 から 1 に収まる") {
                expect(Row.totpRemainingFraction(remainingSeconds: 15, period: 30)) == 0.5
                expect(Row.totpRemainingFraction(remainingSeconds: 40, period: 30)) == 1
                expect(Row.totpRemainingFraction(remainingSeconds: -1, period: 30)) == 0
                expect(Row.totpRemainingFraction(remainingSeconds: 10, period: 0)) == 0
            }

            it("コードを作れないときは棒と残り秒数を出さない") {
                let row = Row(field: SecureMenuItem.Field(label: "T", value: "x", kind: .totp))
                row.updateTOTPDisplay(code: nil, remainingSeconds: 0)
                expect(row.totpProgressView.isHidden) == true
                expect(row.totpRemainingLabel.isHidden) == true
                row.updateTOTPDisplay(code: "123456", remainingSeconds: 18, period: 30)
                expect(row.totpProgressView.isHidden) == false
                expect(row.totpRemainingLabel.stringValue) == L10n.totpRemainingFormat(18)
            }
        }
    }

    // MARK: - Context menu

    /// たまにしか使わない操作をまとめたメニュー
    private static func contextMenuSpecs() {
        describe("行のメニュー（⋯ / 右クリック）") {

            func menu(for row: Row) -> NSMenu? {
                let event = NSEvent.mouseEvent(with: .rightMouseDown, location: .zero,
                                               modifierFlags: [], timestamp: 0, windowNumber: 0,
                                               context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
                guard let event = event else { return nil }
                return row.menu(for: event)
            }

            it("いつも伏せ字にする・セキュアメニューに出さない・上へ移動・下へ移動・削除が並ぶ") {
                let row = Row(field: SecureMenuItem.Field(label: "ID", value: "a"))
                let titles = menu(for: row)?.items.map { $0.isSeparatorItem ? "-" : $0.title }
                expect(titles) == [L10n.secureInfoAlwaysMask, L10n.secureInfoHideInPicker, "-",
                                   L10n.secureInfoMoveUp, L10n.secureInfoMoveDown, "-", L10n.secureInfoRemoveField]
            }

            it("読み取り専用ではメニューを出さない") {
                let row = Row(field: SecureMenuItem.Field(label: "ID", value: "a"), isReadOnly: true)
                expect(menu(for: row)) == nil
            }

            it("上へ移動・下へ移動が移動量を通知する") {
                var reported: [Int] = []
                let row = Row(field: SecureMenuItem.Field(label: "ID", value: "a"))
                row.onMove = { _, offset in reported.append(offset) }
                guard let items = menu(for: row)?.items else { return fail("no menu") }
                _ = items[3].target?.perform(items[3].action, with: items[3])
                _ = items[4].target?.perform(items[4].action, with: items[4])
                expect(reported) == [-1, 1]
            }

            it("メニューの削除が対象の行を通知する") {
                var deleted: String?
                let row = Row(field: SecureMenuItem.Field(fieldID: "f1", label: "ID", value: "a"))
                row.onDelete = { deleted = $0.field.fieldID }
                guard let items = menu(for: row)?.items else { return fail("no menu") }
                guard let item = items.last else { return fail("no item") }
                _ = item.target?.perform(item.action, with: item)
                expect(deleted) == "f1"
            }

            it("いつも伏せ字にするは、いまの設定に印を付け、逆の状態を通知する") {
                var reported: [Bool] = []
                for isPassword in [false, true] {
                    let row = Row(field: SecureMenuItem.Field(label: "ID", value: "a", isPassword: isPassword))
                    row.onMaskToggled = { reported.append($1) }
                    guard let item = menu(for: row)?.items.first else { return fail("no menu") }
                    expect(item.title) == L10n.secureInfoAlwaysMask
                    expect(item.state) == (isPassword ? .on : .off)
                    _ = item.target?.perform(item.action, with: item)
                }
                expect(reported) == [true, false]
            }

            it("セキュアメニューに出さないは、いまの設定に印を付け、逆の状態を通知する。メモには出さない") {
                var reported: [Bool] = []
                for isHidden in [false, true] {
                    let row = Row(field: SecureMenuItem.Field(label: "ID", value: "a", isHiddenInPicker: isHidden))
                    row.onPickerVisibilityToggled = { reported.append($1) }
                    guard let item = menu(for: row)?.items.first(where: { $0.title == L10n.secureInfoHideInPicker }) else { return fail("no menu") }
                    expect(item.state) == (isHidden ? .on : .off)
                    _ = item.target?.perform(item.action, with: item)
                }
                expect(reported) == [true, false]
                let memo = Row(field: SecureMenuItem.Field(label: "X", value: "a", kind: .note))
                expect(menu(for: memo)?.items.map { $0.title }).toNot(contain(L10n.secureInfoHideInPicker))
            }

            // TOTP とメモは伏せ字の設定を持たない。効かない項目を見せない
            it("伏せ字の設定を持たない種別では、その項目を出さない") {
                for kind in [SecureMenuItem.Field.Kind.totp, .note] {
                    let row = Row(field: SecureMenuItem.Field(label: "X", value: "a", kind: kind))
                    let titles = menu(for: row)?.items.map { $0.title } ?? []
                    expect(titles).toNot(contain(L10n.secureInfoAlwaysMask))
                    expect(titles).to(contain(L10n.secureInfoRemoveField))
                }
            }

            it("⋯ ボタンは、出せる操作がある行にだけ並ぶ") {
                let editable = Row(field: SecureMenuItem.Field(label: "ID", value: "a"))
                expect(editable.moreButton.superview is NSStackView) == true
                let readOnly = Row(field: SecureMenuItem.Field(label: "ID", value: "a"), isReadOnly: true)
                expect(readOnly.moreButton.superview is NSStackView) == false
            }
        }
    }
}

private extension SecureMenuItem.Field {
    /// 幅の足りない場面を作るための、長い値のフィールド
    init(label: String, isPassword: Bool, longValue: Bool) {
        self.init(label: label, value: longValue ? String(repeating: "Sample-0000-", count: 12) : "a",
                  isPassword: isPassword)
    }
}
