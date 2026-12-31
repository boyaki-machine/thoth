//
//  PermissionGuide.swift
//
//  Thoth
//
//  貼り付けの権限の設定方法を、OS の画面に合わせて組み立てる
//

import Foundation

/// 権限の案内を出す場面
enum PermissionGuide: Equatable {
    /// 起動時（まだ貼り付けようとしていない）
    case initialSetup
    /// 貼り付けようとしたが、権限がまったく無い
    case pasteBlocked
    /// 貼り付けようとしたが、このアプリは許可されていない（macOS 27.3 以降）
    case targetNotAllowed(PasteTarget)
    /// macOS の確認（「最初に尋ねる」）に利用者が答えて、このアプリへの貼り付けが許可された
    case targetAllowed(PasteTarget)
}

/// 案内に表示する文言。番号つきの手順は、OS の画面で押すボタンの順に並べる。
///
/// **OS のボタン名は、実際の設定画面の表記に合わせる**（Apple のサポート記事には、
/// 「システムの保護を回避」のように画面と違う訳がある）
struct PermissionGuideContent: Equatable {
    let title: String
    let message: String
    let steps: [String]
    /// 補足（警告の理由、別の選び方）
    let notes: [String]
    /// 設定が要るか（許可の状態と、システム設定を開くボタンを出すか）
    let needsSetup: Bool

    /// - Parameters:
    ///   - perApp: アプリ単位で許可を選べる OS か（macOS 27.3 以降）
    ///   - appName: 設定の一覧に出るこのアプリの名前
    init(guide: PermissionGuide, perApp: Bool, appName: String) {
        // 選んだ値がクリップボードにあり、手動で貼り付けられること
        let manualPaste = L10n.permissionGuideManualPaste
        switch guide {
        case .initialSetup:
            title = L10n.permissionGuideTitle
            message = L10n.permissionGuidePurpose
        case .pasteBlocked:
            title = L10n.permissionGuidePasteBlockedTitle
            message = manualPaste + "\n\n" + L10n.permissionGuidePurpose
        case .targetNotAllowed(let target):
            let name = target.name ?? L10n.permissionGuideUnknownApp
            title = L10n.permissionGuideTargetTitle(name)
            message = manualPaste + "\n\n" + L10n.permissionGuideTargetMessage(appName)
            if target.bundleIdentifier != nil {
                // 許可していないアプリの許可を API（kAXTrustedCheckOptionPrompt）で求めても、
                // macOS 27.3.1 は確認を出さずに無視する。設定画面での手順を案内する
                needsSetup = true
                steps = [L10n.permissionGuideStepOpen, L10n.permissionGuideTargetStepAdd(appName, name)]
                notes = [L10n.permissionGuideTargetNoteAllApps(appName)]
                return
            }
        case .targetAllowed(let target):
            title = L10n.permissionGuideTargetAllowedTitle(target.name ?? L10n.permissionGuideUnknownApp)
            message = manualPaste
            needsSetup = false
            steps = []
            notes = []
            return
        }
        needsSetup = true
        if perApp {
            steps = [L10n.permissionGuideStepOpen, L10n.permissionGuideStepAdd(appName),
                     L10n.permissionGuideStepOverride, L10n.permissionGuideStepConfirm]
            notes = [L10n.permissionGuideNoteWarning, L10n.permissionGuideNoteChooseApps]
        } else {
            steps = [L10n.permissionGuideStepOpenLegacy, L10n.permissionGuideStepTurnOnLegacy(appName)]
            notes = []
        }
    }
}

/// 案内を出している間の、許可の状態
enum PermissionGuideStatus: Equatable {
    case waiting
    case grantedForAllApplications
    case grantedForChosenApplications

    init(guide: PermissionGuide, service: AccessibilityService) {
        if service.isTrustedForAllApplications {
            self = .grantedForAllApplications
            return
        }
        switch guide {
        case .targetNotAllowed(let target), .targetAllowed(let target):
            self = service.pastePermission(for: target) == .granted ? .grantedForChosenApplications : .waiting
        case .initialSetup, .pasteBlocked:
            self = service.isTrusted ? .grantedForChosenApplications : .waiting
        }
    }

    var message: String {
        switch self {
        case .waiting: return L10n.permissionGuideStatusWaiting
        case .grantedForAllApplications: return L10n.permissionGuideStatusAllApps
        case .grantedForChosenApplications: return L10n.permissionGuideStatusChosenApps
        }
    }
}
