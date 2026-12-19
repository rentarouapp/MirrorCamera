//
//  MenuBarMenu.swift
//  MirrorCam
//

import ServiceManagement
import SwiftUI

/// メニューバーのアイコンを押すと出るメニュー。
struct MenuBarMenu: View {
    @Environment(\.openWindow) private var openWindow
    @AppStorage(AppSettings.isMirroredKey) private var isMirrored = true
    @State private var launchesAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Button("ミラーを表示") {
            NSApp.setActivationPolicy(.regular)
            openWindow(id: AppSettings.mainWindowID)
            NSApp.activate(ignoringOtherApps: true)
        }
        Toggle("鏡写し", isOn: $isMirrored)
        Divider()
        Toggle("ログイン時に起動", isOn: Binding(
            get: { launchesAtLogin },
            set: { setLaunchesAtLogin($0) }
        ))
        Divider()
        Button("MirrorCam を終了") { NSApp.terminate(nil) }
    }

    private func setLaunchesAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            NSAlert(error: error).runModal()
        }
        let status = SMAppService.mainApp.status
        launchesAtLogin = status == .enabled
        // ユーザーの承認が必要な場合は、ログイン項目の設定画面を開く。
        if enabled, status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        }
    }
}
