import Quick
import Nimble
import AppKit
@testable import Thoth

/// 貼り付けの権限のスペック。
/// macOS 27.3 で「アプリを選択」にすると、AXIsProcessTrusted は 1 つでも許可があれば true になる。
/// 許可していないアプリへ黙って送らないこと、値を手動で貼り付けられるように残すこと、
/// 案内が OS の画面に合っていることを固定する。実際の権限は使わない
class PastePermissionSpec: QuickSpec {

    private static let ownID = "test.own"
    private static let chrome = PasteTarget(name: "Chrome", bundleIdentifier: "test.chrome")
    private static let languages = ["en", "ja", "de", "it", "zh-Hans", "la", "egy"]

    /// 許可の状態を決め打ちにしたサービス
    /// - Parameter allowed: 許可したアプリ。nil なら全体の許可
    private static func perAppService(allowed: [String]?, guides: @escaping (PermissionGuide) -> Void = { _ in }) -> AccessibilityService {
        let system = PastePermissionSystem(isTrusted: { _ in allowed?.isEmpty != true }, canControl: { scope in
            guard let allowed = allowed else { return true }
            guard case .app(let bundleIdentifier) = scope else { return false }
            return allowed.contains(bundleIdentifier)
        })
        return AccessibilityService(system: system, askDetectionTimeout: 0.1, presentGuide: guides)
    }

    private static func legacyService(trusted: Bool) -> AccessibilityService {
        return AccessibilityService(system: PastePermissionSystem(isTrusted: { _ in trusted }, canControl: nil), presentGuide: { _ in })
    }

    override class func spec() {
        permissionSpecs()
        guideSpecs()
        askFirstSpecs()
        localizationSpecs()
        pasteSpecs()
        panelSpecs()
    }

    // MARK: - 判定
    private static func permissionSpecs() {
        describe("貼り付け先への許可の判定") {
            func permission(_ service: AccessibilityService, _ target: PasteTarget?) -> PastePermission {
                return service.pastePermission(for: target, ownBundleIdentifier: ownID)
            }

            it("許可が何も無い → missing") {
                expect(permission(perAppService(allowed: []), chrome)) == .missing
                expect(permission(legacyService(trusted: false), chrome)) == .missing
            }
            it("全体を許可している → どの相手でも granted") {
                let service = perAppService(allowed: nil)
                expect(permission(service, chrome)) == .granted
                expect(permission(service, nil)) == .granted
            }
            it("選んだアプリ → granted、選んでいないアプリ → targetNotAllowed") {
                expect(permission(perAppService(allowed: ["test.chrome"]), chrome)) == .granted
                expect(permission(perAppService(allowed: ["test.other"]), chrome)) == .targetNotAllowed
            }
            it("アプリを選ぶ設定で相手を特定できない → 送らない") {
                let service = perAppService(allowed: ["test.chrome"])
                expect(permission(service, nil)) == .targetNotAllowed
                expect(permission(service, PasteTarget(name: "x", bundleIdentifier: nil))) == .targetNotAllowed
            }
            it("Thoth 自身への貼り付け → 個別の許可は要らない") {
                expect(permission(perAppService(allowed: ["test.chrome"]), PasteTarget(name: "Thoth", bundleIdentifier: ownID))) == .granted
            }
            it("アプリ単位の許可が無い OS → 権限があれば granted") {
                expect(permission(legacyService(trusted: true), chrome)) == .granted
                expect(permission(legacyService(trusted: true), nil)) == .granted
            }
        }
    }

    // MARK: - 案内の内容
    private static func guideSpecs() {
        describe("案内の内容") {
            it("macOS 27.3 以降 → 新しい設定の手順、それより前 → 従来の手順") {
                let new = PermissionGuideContent(guide: .initialSetup, perApp: true, appName: "Thoth")
                expect(new.steps) == [L10n.permissionGuideStepOpen, L10n.permissionGuideStepAdd("Thoth"),
                                      L10n.permissionGuideStepOverride, L10n.permissionGuideStepConfirm]
                let old = PermissionGuideContent(guide: .initialSetup, perApp: false, appName: "Thoth")
                expect(old.steps) == [L10n.permissionGuideStepOpenLegacy, L10n.permissionGuideStepTurnOnLegacy("Thoth")]
                expect(old.notes).to(beEmpty())
            }
            it("起動時 → 用途を説明し、クリップボードの話はしない。貼り付けられなかったとき → 手動で貼り付けられると伝える") {
                let initial = PermissionGuideContent(guide: .initialSetup, perApp: true, appName: "Thoth")
                expect(initial.message) == L10n.permissionGuidePurpose
                let blocked = PermissionGuideContent(guide: .pasteBlocked, perApp: true, appName: "Thoth")
                expect(blocked.message).to(contain(L10n.permissionGuideManualPaste))
            }
            it("強い警告が出る設定 → 理由・Thoth がすること・絞り方を答える。起動時は許可しない場合も答える") {
                let answers = [L10n.permissionGuideWhyAnswer, L10n.permissionGuideUseAnswer, L10n.permissionGuideLimitAnswer]
                let blocked = PermissionGuideContent(guide: .pasteBlocked, perApp: true, appName: "Thoth")
                expect(blocked.notes.map { $0.text }) == answers
                let initial = PermissionGuideContent(guide: .initialSetup, perApp: true, appName: "Thoth")
                expect(initial.notes.map { $0.text }) == answers + [L10n.permissionGuideDeclineAnswer]
                expect(initial.notes.compactMap { $0.question }).to(haveCount(4))
            }
            it("許可していないアプリ → そのアプリ名と、設定画面で許可する手順を出す") {
                let content = PermissionGuideContent(guide: .targetNotAllowed(chrome), perApp: true, appName: "Thoth")
                expect(content.title).to(contain("Chrome"))
                expect(content.steps) == [L10n.permissionGuideStepOpen, L10n.permissionGuideTargetStepAdd("Thoth", "Chrome")]
                expect(content.message).to(contain(L10n.permissionGuideManualPaste))
            }
            it("相手を特定できない → 全体の許可の手順を出す") {
                let target = PasteTarget(name: nil, bundleIdentifier: nil)
                let content = PermissionGuideContent(guide: .targetNotAllowed(target), perApp: true, appName: "Thoth")
                expect(content.steps).to(contain(L10n.permissionGuideStepOverride))
            }
            it("許可の変化 → 全体・選んだアプリ・まだ、を区別する") {
                expect(PermissionGuideStatus(guide: .initialSetup, service: perAppService(allowed: []))) == .waiting
                expect(PermissionGuideStatus(guide: .initialSetup, service: perAppService(allowed: ["a"]))) == .grantedForChosenApplications
                expect(PermissionGuideStatus(guide: .initialSetup, service: perAppService(allowed: nil))) == .grantedForAllApplications
                expect(PermissionGuideStatus(guide: .targetNotAllowed(chrome), service: perAppService(allowed: ["a"]))) == .waiting
                expect(PermissionGuideStatus(guide: .targetNotAllowed(chrome), service: perAppService(allowed: ["test.chrome"]))) == .grantedForChosenApplications
                expect(PermissionGuideStatus(guide: .initialSetup, service: legacyService(trusted: true))) == .grantedForAllApplications
            }
        }
    }

    // MARK: - 最初に尋ねる
    /// OS の確認の出方を決め打ちにして、案内がどう出るかを見る
    private final class AskFirstSystem {
        var isAsking = false
        var isAllowed = false
        var asked = 0
        var guides = [PermissionGuide]()
        lazy var service = AccessibilityService(
            system: PastePermissionSystem(
                isTrusted: { _ in true },
                canControl: { [weak self] in $0 != .allApplications && self?.isAllowed == true },
                askIfNeeded: { [weak self] in self?.asked += 1 },
                isAsking: { [weak self] in self?.isAsking == true }),
            askDetectionTimeout: 0.3, presentGuide: { [weak self] in self?.guides.append($0) })
    }

    private static func askFirstSpecs() {
        describe("macOS の確認（最初に尋ねる）") {
            var system: AskFirstSystem!
            var saved: PasteboardSnapshot!
            beforeEach {
                system = AskFirstSystem()
                saved = PasteboardSnapshot(pasteboard: .general)
            }
            afterEach { saved.restore(to: .general) }

            /// 確認が出てから、答えて閉じるまで。確認が出ている間に案内が重ならないことも見る
            func answer(allow: Bool, beforeClosing: () -> Void = {}) {
                system.service.showGuide(for: .targetNotAllowed, target: chrome)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { system.isAsking = true }
                expect(system.guides).toAlways(beEmpty(), until: .milliseconds(800))
                expect(system.asked) == 1
                beforeClosing()
                system.isAllowed = allow
                system.isAsking = false
            }

            it("確認が出た → 案内を重ねない。許可されたら、貼り付けられることを伝える") {
                answer(allow: true)
                expect(system.guides).toEventually(equal([.targetAllowed(chrome)]), timeout: .seconds(2))
            }
            it("確認で断られた → 何も出さない") {
                answer(allow: false)
                expect(system.guides).toAlways(beEmpty(), until: .seconds(1))
            }
            it("答える前にクリップボードが変わった → 貼り付けられるとは言わない") {
                answer(allow: true, beforeClosing: { NSPasteboard.general.clearContents() })
                expect(system.guides).toAlways(beEmpty(), until: .seconds(1))
            }
            it("確認が出ない（拒否されているアプリ） → 案内を出す") {
                system.service.showGuide(for: .targetNotAllowed, target: chrome)
                expect(system.guides).toEventually(equal([.targetNotAllowed(chrome)]), timeout: .seconds(2))
            }
        }
    }

    // MARK: - 文言
    private static func strings(_ language: String) -> [String: String] {
        guard let path = Bundle.main.path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: language),
              let table = NSDictionary(contentsOfFile: path) as? [String: String] else {
            fail("\(language) の文言を読めない")
            return [:]
        }
        return table.filter { $0.key.hasPrefix("Permission Guide ") }
    }

    private static func localizationSpecs() {
        describe("案内の文言") {
            it("すべての言語にそろっていて、差し込む値の数が英語と同じ") {
                func placeholders(_ text: String) -> Set<String> {
                    let normalized = text.replacingOccurrences(of: "%@", with: "%1$@")
                    return Set(["%1$@", "%2$@"].filter { normalized.contains($0) })
                }
                let english = strings("en")
                expect(english).toNot(beEmpty())
                for language in languages {
                    let table = strings(language)
                    expect(Set(table.keys)).to(equal(Set(english.keys)), description: language)
                    for (key, value) in table {
                        expect(placeholders(value)).to(equal(placeholders(english[key] ?? "")), description: "\(language): \(key)")
                    }
                }
            }
            it("設定とボタンの名前が、macOS 27.3 の画面の表記と同じ") {
                // 設定名、全体を許可するボタン、確定ボタン、アプリを選ぶボタン、最初に尋ねる、の順
                let labels: [String: [String]] = [
                    "en": ["System & App Protection Override", "Override System Protections", "Allow System & App Protection Override",
                           "Choose Apps", "Ask First"],
                    "ja": ["システムとアプリの保護の上書き", "システム保護を上書き", "システムとアプリの保護の上書きを許可",
                           "アプリを選択", "最初に尋ねる"],
                    "de": ["Umgehen von Schutzfunktionen für System und Apps", "Schutzfunktionen des Systems umgehen",
                           "Umgehen der Schutzfunktionen für System und Apps erlauben", "Apps", "Erst fragen"],
                    "it": ["Ignora protezioni di sistema e app", "Ignora protezioni di sistema", "Consenti di ignorare le protezioni di sistema e app",
                           "Scegli app", "Chiedi prima"],
                    "zh-Hans": ["系统与App保护覆盖", "覆盖系统保护", "允许系统与App保护覆盖", "选取App", "先请求许可"]
                ]
                for (language, label) in labels {
                    let table = strings(language)
                    expect(table["Permission Guide Step Open"]).to(contain(label[0]), description: language)
                    expect(table["Permission Guide Step Override"]).to(contain(label[1]), description: language)
                    expect(table["Permission Guide Step Confirm"]).to(contain(label[2]), description: language)
                    expect(table["Permission Guide Limit Answer"]).to(contain(label[3], label[4]), description: language)
                }
            }
        }
    }

    // MARK: - 貼り付け
    private static func pasteSpecs() {
        describe("許可していないアプリへの貼り付け") {
            var guides = [PermissionGuide]()
            var saved: PasteboardSnapshot!

            beforeEach {
                guides = []
                saved = PasteboardSnapshot(pasteboard: .general)
                let defaults = UserDefaults(suiteName: "PastePermissionSpec")!
                defaults.set(true, forKey: Constants.UserDefaults.inputPasteCommand)
                AppEnvironment.push(environment: Environment(
                    pasteService: PasteService(pasteTarget: { chrome }),
                    accessibilityService: perAppService(allowed: ["test.other"]) { guides.append($0) },
                    defaults: defaults))
            }
            afterEach {
                _ = AppEnvironment.popLast()
                UserDefaults().removePersistentDomain(forName: "PastePermissionSpec")
                saved.restore(to: .general)
            }

            it("⌘V を送らず、貼り付け先を示して案内する") {
                expect(AppEnvironment.current.pasteService.paste()) == false
                expect(guides).toEventually(equal([.targetNotAllowed(chrome)]))
            }
            it("直接入力も送らず、案内する") {
                expect(AppEnvironment.current.pasteService.typeString("123456")) == false
                expect(guides).toEventually(equal([.targetNotAllowed(chrome)]))
            }
            it("秘匿値 → 元の内容へ戻す時間を過ぎても、手動で貼り付けられるように残す") {
                MenuManager().outputSecureSelection(SecureFieldSelection(
                    parentItemID: "p", fieldValue: "dummy-value", fieldIndex: 0))
                expect(guides).toEventually(haveCount(1))
                waitUntil(timeout: .seconds(5)) { done in
                    DispatchQueue.main.asyncAfter(deadline: .now() + PasteService.concealedPasteRestoreDelay + 0.5) { done() }
                }
                expect(NSPasteboard.general.string(forType: .deprecatedString)) == "dummy-value"
            }
            it("TOTP → コードを秘匿マーカー付きでクリップボードに置く") {
                NSPasteboard.general.clearContents()
                MenuManager().outputSecureSelection(SecureFieldSelection(
                    parentItemID: "p", fieldValue: "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ", fieldIndex: 0, kind: .totp))
                expect(NSPasteboard.general.string(forType: .deprecatedString)?.count).toEventually(equal(6), timeout: .seconds(2))
                expect(NSPasteboard.general.types).to(contain(Constants.Pasteboard.concealedType))
                // 次のテストに案内が混ざらないように、出るまで待つ
                expect(guides).toEventually(haveCount(1))
            }
        }
    }

    // MARK: - パネル
    private static func panelSpecs() {
        describe("案内のパネル") {
            it("Thoth を前面にせず、設定中も手前に残る") {
                let panel = PermissionGuidePanel(guide: .initialSetup, service: perAppService(allowed: []))
                expect(panel.styleMask).to(contain(.nonactivatingPanel))
                expect(panel.level) == .floating
                expect(panel.hidesOnDeactivate) == false
            }
            it("どの場面でも、文言とボタンがはみ出さず、画面に収まる高さになる") {
                let long = PasteTarget(name: String(repeating: "長い名前 ", count: 30), bundleIdentifier: "test.long")
                let guides: [PermissionGuide] = [.initialSetup, .pasteBlocked, .targetNotAllowed(chrome), .targetNotAllowed(long),
                                                 .targetAllowed(long)]
                for guide in guides {
                    for service in [perAppService(allowed: []), legacyService(trusted: false)] {
                        let panel = PermissionGuidePanel(guide: guide, service: service)
                        guard let content = panel.contentView else { return fail("中身が無い") }
                        content.layoutSubtreeIfNeeded()
                        expect(content.frame.width) == PermissionGuidePanel.contentWidth
                        expect(content.frame.height) < 800
                        var stack = content.subviews
                        while let view = stack.popLast() {
                            let frame = view.convert(view.bounds, to: content)
                            expect(content.bounds.insetBy(dx: -4, dy: -4).contains(frame)).to(beTrue(), description: "\(guide) \(view)")
                            if !(view is NSControl) { stack += view.subviews }
                        }
                    }
                }
            }
            it("表示中に許可された → 表示が変わり、利用者が閉じなくても閉じる") {
                var trusted = false
                let system = PastePermissionSystem(isTrusted: { _ in trusted }, canControl: { _ in trusted })
                let panel = PermissionGuidePanel(guide: .initialSetup, service: AccessibilityService(system: system, presentGuide: { _ in }),
                                                 autoCloseDelay: 0.3)
                panel.orderFrontRegardless()
                expect(panel.status) == .waiting
                expect(panel.closeButton.title) == L10n.permissionGuideLater
                trusted = true
                panel.refreshStatus()
                expect(panel.statusLabel.stringValue) == L10n.permissionGuideStatusAllApps
                expect(panel.closeButton.title) == L10n.close
                expect(panel.isVisible) == true
                expect(panel.isVisible).toEventually(beFalse(), timeout: .seconds(2))
            }
        }
    }
}
