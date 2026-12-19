//
//  MirrorCamApp.swift
//  MirrorCam
//
//  Created by rentaro.uejo on 2026/12/18.
//

import SwiftUI

@main
struct MirrorCamApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var camera = CameraManager()
    @AppStorage(AppSettings.isMirroredKey) private var isMirrored = true

    var body: some Scene {
        // ウィンドウは1つだけ。閉じてもメニューバーに常駐する。
        Window("MirrorCam", id: AppSettings.mainWindowID) {
            ContentView()
                .environmentObject(camera)
        }
        .defaultSize(width: 960, height: 540)
        .commands {
            // 標準の「表示」メニューに追加する。
            CommandGroup(after: .toolbar) {
                Toggle("鏡写し", isOn: $isMirrored)
                    .keyboardShortcut("m", modifiers: [.command, .shift])
            }
        }

        MenuBarExtra("MirrorCam", systemImage: "person.crop.circle") {
            MenuBarMenu()
        }
    }
}

enum AppSettings {
    static let isMirroredKey = "isMirrored"
    static let mainWindowID = "main"
}
