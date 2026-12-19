//
//  AppDelegate.swift
//  MirrorCam
//

import AppKit

/// メニューバーへの常駐と、Dock アイコンの出し入れを受け持つ。
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // ログイン時の自動起動では、ウィンドウを出さずメニューバーにだけ常駐する。
        if Self.isLaunchedAsLoginItem {
            NSApp.windows.filter(\.canBecomeMain).forEach { $0.close() }
            NSApp.setActivationPolicy(.accessory)
        }
    }

    /// ウィンドウを閉じても終了せず、メニューバーに残る。
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private static var isLaunchedAsLoginItem: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent else { return false }
        return event.eventID == AEEventID(kAEOpenApplication)
            && event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue
                == OSType(keyAELaunchedAsLogInItem)
    }
}
