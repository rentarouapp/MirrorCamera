//
//  MirrorCamApp.swift
//  MirrorCam
//
//  Created by rentaro.uejo on 2026/12/18.
//

import SwiftUI

@main
struct MirrorCamApp: App {
    @StateObject private var camera = CameraManager()
    @AppStorage(AppSettings.isMirroredKey) private var isMirrored = true

    var body: some Scene {
        // ウィンドウは1つだけ。閉じたらアプリも終了する。
        Window("MirrorCam", id: "main") {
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
    }
}

enum AppSettings {
    static let isMirroredKey = "isMirrored"
}
