//
//  ScreenLockObserver.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// 画面ロックとスリープを知らせる。秘匿値を出す画面を、離席の間に開いたままにしないために使う。
/// 持っている間だけ働く。`handler` はメインスレッドで呼ばれる
final class ScreenLockObserver {

    private let workspaceObserver: NSObjectProtocol
    private let distributedObserver: NSObjectProtocol

    init(handler: @escaping () -> Void) {
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in handler() }
        distributedObserver = DistributedNotificationCenter.default().addObserver(
            forName: CPYSecureInfoSplitViewController.screenIsLockedNotification, object: nil, queue: .main) { _ in handler() }
    }

    deinit {
        NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
        DistributedNotificationCenter.default().removeObserver(distributedObserver)
    }
}
