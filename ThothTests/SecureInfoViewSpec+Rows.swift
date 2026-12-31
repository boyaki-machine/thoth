import Quick
import Nimble
import AppKit
@testable import Thoth

/// フィールド行の表示・URL を開く・詳細ペインの行・画面の組み立て
extension SecureInfoViewSpec {

    // MARK: - Field row rendering

    /// 行ビューが「値をどう見せるか」。TOTP secret とマスク値を
    /// 画面へ出さないことを固定する
    static func fieldRowSpecs() {
        describe("フィールド行の表示") {
            typealias Row = SecureFieldRowView

            it("通常フィールドは値をそのまま表示する") {
                let field = SecureMenuItem.Field(label: "ID", value: "alice")
                expect(Row.displayedValue(for: field, isRevealed: false)) == "alice"
            }

            it("マスク指定は伏せ字にし、表示切替で平文になる") {
                let field = SecureMenuItem.Field(label: "PW", value: "s3cr3t", isPassword: true)
                expect(Row.displayedValue(for: field, isRevealed: false)) == Row.maskedPlaceholder
                expect(Row.displayedValue(for: field, isRevealed: true)) == "s3cr3t"
            }

            // TOTP は secret を決して画面に出さない。表示はその時点のコードだけ
            it("TOTP は表示切替に関係なく値を出さない") {
                let field = SecureMenuItem.Field(label: "TOTP", value: "JBSWY3DPEHPK3PXP", kind: .totp)
                expect(Row.displayedValue(for: field, isRevealed: false)) == ""
                expect(Row.displayedValue(for: field, isRevealed: true)) == ""
            }

            it("URL とメモは値をそのまま表示する") {
                let url = SecureMenuItem.Field(label: "URL", value: "https://example.com", kind: .url)
                let note = SecureMenuItem.Field(label: "Memo", value: "line1\nline2", kind: .note)
                expect(Row.displayedValue(for: url, isRevealed: false)) == "https://example.com"
                expect(Row.displayedValue(for: note, isRevealed: false)) == "line1\nline2"
            }

            // メモはマスクを持たない種別。旧データで isPassword が立っていても
            // 解除できない伏せ字にせず、そのまま表示する
            it("旧データでマスク指定が残っているメモもそのまま表示する") {
                let field = SecureMenuItem.Field(label: "Memo", value: "note body", isPassword: true, kind: .note)
                expect(Row.displayedValue(for: field, isRevealed: false)) == "note body"
                expect(Row.displayedValue(for: field, isRevealed: true)) == "note body"
            }

            it("TOTP の表示は桁区切りと残り秒数を含む") {
                expect(Row.totpDisplayString(code: "123456")) == "123 456"
                expect(Row.totpDisplayString(code: "12345678")) == "1234 5678"
            }

            // 境界値: secret を解釈できない場合でも画面が壊れない
            it("コードを生成できない TOTP はプレースホルダーを表示する") {
                expect(Row.totpDisplayString(code: nil)) == "------"
            }

            it("マスクを持つ行だけ表示切替が効く") {
                let masked = SecureFieldRowView(field: SecureMenuItem.Field(label: "PW", value: "s3cr3t", isPassword: true))
                masked.toggleReveal()
                expect(masked.isRevealed) == true
                expect(masked.valueField.stringValue) == "s3cr3t"
                masked.hideRevealedValue()
                expect(masked.isRevealed) == false
                expect(masked.valueField.stringValue) == SecureFieldRowView.maskedPlaceholder

                // マスク指定の無いフィールドでは切り替わらない
                let plain = SecureFieldRowView(field: SecureMenuItem.Field(label: "ID", value: "alice"))
                plain.toggleReveal()
                expect(plain.isRevealed) == false
                expect(plain.valueField.stringValue) == "alice"
            }

            // 押せないボタンは並べない（TOTP に表示切替、URL 以外に「開く」を出さない）
            it("種別に応じたボタンだけを並べる") {
                func buttonCount(_ field: SecureMenuItem.Field) -> Int {
                    let row = SecureFieldRowView(field: field)
                    return [row.revealButton, row.openButton, row.copyButton]
                        .filter { $0.superview is NSStackView }.count
                }
                expect(buttonCount(SecureMenuItem.Field(label: "ID", value: "a"))) == 1
                expect(buttonCount(SecureMenuItem.Field(label: "PW", value: "a", isPassword: true))) == 2
                expect(buttonCount(SecureMenuItem.Field(label: "URL", value: "a", kind: .url))) == 2
                expect(buttonCount(SecureMenuItem.Field(label: "T", value: "a", kind: .totp))) == 1
                // メモはマスクを持たないため、コピーだけが並ぶ
                expect(buttonCount(SecureMenuItem.Field(label: "M", value: "a", kind: .note))) == 1
            }

            it("メモは複数行ビュー、それ以外は単一行ビューに値が入る") {
                let note = SecureFieldRowView(field: SecureMenuItem.Field(label: "M", value: "a\nb", kind: .note))
                expect(note.noteTextView.string) == "a\nb"

                let plain = SecureFieldRowView(field: SecureMenuItem.Field(label: "ID", value: "alice"))
                expect(plain.valueField.stringValue) == "alice"
            }

            // メモ内の URL を自動リンク化すると、クリックだけで外部アプリが開いてしまう
            it("メモの自動リンク検出は無効にする") {
                let note = SecureFieldRowView(field: SecureMenuItem.Field(label: "M", value: "https://example.com", kind: .note))
                expect(note.noteTextView.isAutomaticLinkDetectionEnabled) == false
            }

            // コード生成の NSTextView はスクロールビューへの載せ方を自前で設定しないと
            // 本文が折り返されず、行数に応じたスクロールもできない
            it("メモのテキストビューが折り返しと縦スクロールの設定を持つ") {
                let note = SecureFieldRowView(field: SecureMenuItem.Field(label: "M", value: "a\nb", kind: .note))
                expect(note.noteTextView.isVerticallyResizable) == true
                expect(note.noteTextView.isHorizontallyResizable) == false
                expect(note.noteTextView.textContainer?.widthTracksTextView) == true
            }

            it("メモの行に表示切替を出さない") {
                let field = SecureMenuItem.Field(label: "M", value: "line1\nline2", isPassword: true, kind: .note)
                let row = SecureFieldRowView(field: field)
                expect(row.noteTextView.string) == "line1\nline2"
                expect(row.revealButton.superview is NSStackView) == false
                // 切り替えようとしても何も起きない
                row.toggleReveal()
                expect(row.isRevealed) == false
                expect(row.noteTextView.string) == "line1\nline2"
            }

            // マスク指定の URL では表示切替・開く・コピーの 3 つが並ぶ
            it("マスク指定の URL では 3 つのボタンが並ぶ") {
                let field = SecureMenuItem.Field(label: "URL", value: "https://example.com", isPassword: true, kind: .url)
                let row = SecureFieldRowView(field: field)
                let shown = [row.revealButton, row.openButton, row.copyButton]
                    .filter { $0.superview is NSStackView }
                expect(shown.count) == 3
                // マスク中でも「開く」対象は実際の値
                expect(row.valueField.stringValue) == SecureFieldRowView.maskedPlaceholder
                expect(CPYSecureInfoDetailViewController.openableURL(from: row.field.value)?.host) == "example.com"
            }
        }
    }

    static func noteHeightSpecs() {
        describe("複数行の欄の高さ") {

            it("中身に合わせて伸び、掴み手で決めた高さが優先される") {
                expect(NoteScrollView.height(content: 10, manual: nil)) == NoteScrollView.minimumHeight
                expect(NoteScrollView.height(content: 200, manual: nil)) == 200
                expect(NoteScrollView.height(content: 5_000, manual: nil)) == NoteScrollView.maximumAutomaticHeight
                expect(NoteScrollView.height(content: 10, manual: 600)) == 600
                expect(NoteScrollView.height(content: 10, manual: 5)) == NoteScrollView.minimumHeight
            }

            it("掴み手で決めた高さは、行を作り直しても残り、自動にも戻せる") {
                let field = SecureMenuItem.Field(label: "Memo", value: "a", kind: .note)
                let first = SecureFieldRowView(field: field, isReadOnly: false)
                first.noteScrollView.setManualHeight(300)
                let second = SecureFieldRowView(field: field, isReadOnly: false)
                second.noteScrollView.updateHeight()
                expect(second.noteScrollView.currentHeight) == 300
                second.noteScrollView.setManualHeight(nil)
                expect(second.noteScrollView.currentHeight) == NoteScrollView.minimumHeight
            }
        }
    }

    // MARK: - URL opening

    /// ボタン 1 つで外部アプリが起動するため、開いてよいスキームを厳密に絞る
    static func openableURLSpecs() {
        describe("URL を開く判定") {
            typealias Detail = CPYSecureInfoDetailViewController

            it("http と https を許可する") {
                expect(Detail.openableURL(from: "https://example.com")?.absoluteString) == "https://example.com"
                expect(Detail.openableURL(from: "http://example.com/login")?.absoluteString) == "http://example.com/login"
            }

            it("大文字のスキームも許可する") {
                expect(Detail.openableURL(from: "HTTPS://example.com")?.scheme?.lowercased()) == "https"
            }

            it("前後の空白を無視する") {
                expect(Detail.openableURL(from: "  https://example.com \n")?.host) == "example.com"
            }

            // 特殊値: インポートしたデータや打ち間違いで危険なスキームが入りうる
            it("file:// や独自スキームは拒否する") {
                expect(Detail.openableURL(from: "file:///etc/passwd")) == nil
                expect(Detail.openableURL(from: "ftp://example.com")) == nil
                expect(Detail.openableURL(from: "javascript:alert(1)")) == nil
                expect(Detail.openableURL(from: "mailto:someone@example.com")) == nil
                expect(Detail.openableURL(from: "x-apple-script://run")) == nil
            }

            it("ホスト名の無い URL は拒否する") {
                expect(Detail.openableURL(from: "https://")) == nil
                expect(Detail.openableURL(from: "http://")) == nil
            }

            it("スキームの無い文字列や空文字は拒否する") {
                expect(Detail.openableURL(from: "example.com")) == nil
                expect(Detail.openableURL(from: "")) == nil
                expect(Detail.openableURL(from: "   ")) == nil
                expect(Detail.openableURL(from: "not a url at all")) == nil
            }

            it("クエリやポートを含む URL は許可する") {
                expect(Detail.openableURL(from: "https://example.com:8443/path?a=1&b=2")?.port) == 8443
            }
        }
    }

    // MARK: - Detail pane rows

    static func detailRowBuildingSpecs() {
        describe("詳細ペインの行構築") {

            func makeDetail() -> CPYSecureInfoDetailViewController {
                let detailViewController = CPYSecureInfoDetailViewController()
                _ = detailViewController.view
                return detailViewController
            }

            it("フィールドの数だけ行を並べる（メモも含む）") {
                let detail = makeDetail()
                detail.show(item: sampleItems()[2])
                expect(detail.fieldRows.count) == 2
                expect(detail.fieldRows.map { $0.field.label }) == ["ID", "メモ"]
            }

            it("選択なしでは行を出さない") {
                let detail = makeDetail()
                detail.show(item: nil)
                expect(detail.fieldRows).to(beEmpty())
                expect(detail.displayedItem?.itemID) == nil
            }

            // 操作シーケンス: アイテムを切り替えても前のアイテムの行が残らない
            it("アイテムを切り替えると行が作り直される") {
                let detail = makeDetail()
                detail.show(item: sampleItems()[0])
                expect(detail.fieldRows.count) == 2
                detail.show(item: sampleItems()[1])
                expect(detail.fieldRows.map { $0.field.label }) == ["Login ID", "TOTP"]
            }

            // 行ビューを使い捨てにしている理由そのもの。
            // 再利用があると「表示中のパスワードが別アイテムの行に残る」事故になる
            it("アイテムを切り替えると表示中の平文が残らない") {
                let detail = makeDetail()
                detail.show(item: sampleItems()[0])
                detail.fieldRows[1].toggleReveal()
                expect(detail.fieldRows[1].isRevealed) == true

                detail.show(item: sampleItems()[0])
                expect(detail.fieldRows[1].isRevealed) == false
                expect(detail.fieldRows[1].valueField.stringValue) == SecureFieldRowView.maskedPlaceholder
            }

            it("表示中の平文をまとめて伏せ字に戻せる") {
                let detail = makeDetail()
                detail.show(item: sampleItems()[0])
                detail.fieldRows[1].toggleReveal()
                detail.hideAllRevealedValues()
                expect(detail.fieldRows.allSatisfy { !$0.isRevealed }) == true
            }

            // コピー対象: TOTP は secret ではなくその時点のコード
            it("TOTP のコピー対象は 6 桁のコードで secret ではない") {
                let detail = makeDetail()
                let secret = "otpauth://totp/AWS?secret=JBSWY3DPEHPK3PXP"
                let field = SecureMenuItem.Field(label: "TOTP", value: secret, kind: .totp)
                let copied = detail.copyableValue(of: field)
                expect(copied?.count) == 6
                expect(copied) != secret
            }

            it("通常フィールドのコピー対象は値そのもの") {
                let detail = makeDetail()
                let field = SecureMenuItem.Field(label: "PW", value: "s3cr3t", isPassword: true)
                expect(detail.copyableValue(of: field)) == "s3cr3t"
            }

            it("解釈できない TOTP はコピー対象を返さない") {
                let detail = makeDetail()
                let field = SecureMenuItem.Field(label: "TOTP", value: "not-a-secret!!!", kind: .totp)
                expect(detail.copyableValue(of: field)) == nil
            }

            it("TOTP 行は現在のコードと残り秒数を表示する") {
                let detail = makeDetail()
                detail.show(item: sampleItems()[1])
                detail.refreshTOTPRows()
                let totpRow = detail.fieldRows.first { $0.field.isTOTP }
                expect(totpRow?.valueField.stringValue).to(match(#"^\d{3} \d{3}$"#))
                expect(totpRow?.totpRemainingLabel.stringValue).to(match(#"\d"#))
                // secret は画面に出ない
                expect(totpRow?.valueField.stringValue).toNot(contain("JBSWY3DPEHPK3PXP"))
            }

            it("フィールドを持たないアイテムでも破綻しない") {
                let detail = makeDetail()
                detail.show(item: SecureMenuItem(title: "Empty"))
                expect(detail.fieldRows).to(beEmpty())
                expect(detail.titleField.stringValue) == "Empty"
                expect(detail.placeholderLabel.isHidden) == true
            }
        }
    }

    // MARK: - View integration
    //
    // ウィンドウを実際に表示せず、ビューの組み立てとエディタとの連携だけを検証する。
    // Keychain には触れず、エディタへ直接アイテムを流し込む
    static func viewIntegrationSpecs() {
        describe("ビューの組み立て") {

            it("2 ペイン構成でサイドバーは折りたためない") {
                let splitViewController = CPYSecureInfoSplitViewController()
                _ = splitViewController.view
                expect(splitViewController.splitViewItems.count) == 2
                // 折りたためると右ペインだけになり、アイテムを選び直せなくなる
                expect(splitViewController.splitViewItems[0].canCollapse) == false
                expect(splitViewController.splitViewItems[0].minimumThickness) == 180
            }

            it("一覧に表示対象の件数が並び、絞り込みに追従する") {
                let editor = makeEditor()
                let listViewController = CPYSecureInfoListViewController(editor: editor)
                _ = listViewController.view
                listViewController.reload()
                expect(listViewController.tableView.numberOfRows) == 3

                editor.setQuery("github")
                listViewController.reload()
                expect(listViewController.tableView.numberOfRows) == 1
            }

            it("再読み込みで先頭が選択され、詳細へ通知される") {
                let editor = makeEditor()
                let listViewController = CPYSecureInfoListViewController(editor: editor)
                _ = listViewController.view
                var notified: [String?] = []
                listViewController.onSelectionChange = { notified.append($0?.itemID) }

                listViewController.reload()
                expect(notified.last.flatMap { $0 }) == "github"
                expect(listViewController.tableView.selectedRow) == 0
            }

            // 操作シーケンス: j / k 相当の移動。端では動かない
            it("選択を上下に動かせて端では止まる") {
                let editor = makeEditor()
                let listViewController = CPYSecureInfoListViewController(editor: editor)
                _ = listViewController.view
                listViewController.reload()

                listViewController.moveSelection(by: 1)
                expect(editor.selectedItem?.itemID) == "aws"
                listViewController.moveSelection(by: -1)
                expect(editor.selectedItem?.itemID) == "github"
                listViewController.moveSelection(by: -1)
                expect(editor.selectedItem?.itemID) == "github"

                listViewController.moveSelection(by: 2)
                expect(editor.selectedItem?.itemID) == "accounting"
                listViewController.moveSelection(by: 1)
                expect(editor.selectedItem?.itemID) == "accounting"
            }

            it("アイテムが 0 件でも移動操作で破綻しない") {
                let editor = SecureInfoEditor()
                let listViewController = CPYSecureInfoListViewController(editor: editor)
                _ = listViewController.view
                listViewController.reload()
                listViewController.moveSelection(by: 1)
                expect(listViewController.tableView.numberOfRows) == 0
                expect(editor.selectedItem?.itemID) == nil
            }

            it("詳細ペインは選択なしでプレースホルダー、選択ありでタイトルを表示する") {
                let detailViewController = CPYSecureInfoDetailViewController()
                _ = detailViewController.view

                expect(detailViewController.titleField.isHidden) == true
                expect(detailViewController.placeholderLabel.isHidden) == false

                detailViewController.show(item: sampleItems()[1])
                expect(detailViewController.titleField.isHidden) == false
                expect(detailViewController.titleField.stringValue) == "AWS Console"
                expect(detailViewController.placeholderLabel.isHidden) == true

                // 絞り込みで選択が隠れた場合は再びプレースホルダーへ戻る
                detailViewController.show(item: nil)
                expect(detailViewController.titleField.isHidden) == true
                expect(detailViewController.placeholderLabel.isHidden) == false
            }
        }
    }
}
