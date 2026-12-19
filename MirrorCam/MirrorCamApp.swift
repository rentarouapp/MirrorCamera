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
    @State private var zoom: CGFloat = 1

    var body: some Scene {
        // ウィンドウは1つだけ。閉じたらアプリも終了する。
        Window("MirrorCam", id: "main") {
            ContentView(zoom: $zoom)
                .environmentObject(camera)
        }
        .defaultSize(width: 960, height: 540)
        .commands {
            // 標準の「表示」メニューに追加する。
            CommandGroup(after: .toolbar) {
                Toggle("鏡写し", isOn: $isMirrored)
                    .keyboardShortcut("m", modifiers: [.command, .shift])
                Divider()
                Button("拡大") { zoom = Zoom.clamped(zoom * Zoom.step) }
                    .keyboardShortcut("+")
                Button("縮小") { zoom = Zoom.clamped(zoom / Zoom.step) }
                    .keyboardShortcut("-")
                Button("等倍") { zoom = 1 }
                    .keyboardShortcut("0")
                Divider()
            }
        }
    }
}

enum AppSettings {
    static let isMirroredKey = "isMirrored"
    static let lastSelectedCameraIDKey = "lastSelectedCameraID"
    static let isCenterStageEnabledKey = "isCenterStageEnabled"
}
