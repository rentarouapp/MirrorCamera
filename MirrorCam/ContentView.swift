//
//  ContentView.swift
//  MirrorCam
//
//  Created by rentaro.uejo on 2026/12/18.
//

import AppKit
import AVFoundation
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var camera: CameraManager
    @AppStorage(AppSettings.isMirroredKey) private var isMirrored = true

    var body: some View {
        ZStack {
            CameraPreview(
                session: camera.session,
                isMirrored: isMirrored,
                configurationRevision: camera.configurationRevision
            )
            statusOverlay
        }
        .frame(minWidth: 480, minHeight: 270)
        .background(.black)
        .toolbar {
            ToolbarItem {
                Picker("カメラ", selection: $camera.selectedDeviceID) {
                    if camera.devices.isEmpty {
                        Text("カメラなし").tag(String?.none)
                    }
                    ForEach(camera.devices, id: \.uniqueID) { device in
                        Text(label(for: device)).tag(Optional(device.uniqueID))
                    }
                }
                .disabled(camera.devices.isEmpty)
            }
            ToolbarItem {
                Toggle(isOn: $isMirrored) {
                    Label("鏡写し", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                }
                .help("鏡写しの切り替え（⇧⌘M）")
            }
        }
        .task {
            NSApp.setActivationPolicy(.regular)
            await camera.start()
        }
        .onDisappear {
            // 閉じたらカメラを止め、Dock から消してメニューバーだけに残る。
            camera.stop()
            NSApp.setActivationPolicy(.accessory)
        }
    }

    @ViewBuilder
    private var statusOverlay: some View {
        switch camera.status {
        case .idle, .running:
            EmptyView()
        case .unauthorized:
            message(
                "カメラへのアクセスが許可されていません。",
                detail: "システム設定の「プライバシーとセキュリティ」→「カメラ」で MirrorCam を許可してください。"
            ) {
                Button("システム設定を開く") { openCameraPrivacySettings() }
            }
        case .noDevice:
            message(
                "カメラが見つかりません。",
                detail: "iPhone を Mac の近くに置いてロックし、連係カメラが使える状態か確認してください。"
            ) { EmptyView() }
        case .failed(let reason):
            message("カメラを開始できませんでした。", detail: reason) { EmptyView() }
        }
    }

    private func message<Actions: View>(
        _ title: String,
        detail: String,
        @ViewBuilder actions: () -> Actions
    ) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "web.camera")
                .font(.system(size: 40))
            Text(title).font(.headline)
            Text(detail)
                .font(.callout)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            actions()
        }
        .foregroundStyle(.white)
        .padding(32)
        .frame(maxWidth: 440)
    }

    private func label(for device: AVCaptureDevice) -> String {
        device.isContinuityCamera ? "\(device.localizedName)（連係カメラ）" : device.localizedName
    }

    private func openCameraPrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") else { return }
        NSWorkspace.shared.open(url)
    }
}
