//
//  CameraPreview.swift
//  MirrorCam
//
//  Created by rentaro.uejo on 2026/12/18.
//

import AVFoundation
import SwiftUI

/// AVCaptureVideoPreviewLayer を SwiftUI に載せるビュー。
struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession
    let isMirrored: Bool
    let configurationRevision: Int

    func makeNSView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        return view
    }

    func updateNSView(_ nsView: PreviewView, context: Context) {
        nsView.setMirrored(isMirrored)
    }
}

final class PreviewView: NSView {
    let previewLayer = AVCaptureVideoPreviewLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer = CALayer()
        layer?.backgroundColor = NSColor.black.cgColor
        previewLayer.videoGravity = .resizeAspect
        layer?.addSublayer(previewLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer.frame = bounds
        CATransaction.commit()
    }

    /// 接続の反転が使えればそれを使い、使えなければレイヤーを左右反転する。
    func setMirrored(_ mirrored: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let connection = previewLayer.connection, connection.isVideoMirroringSupported {
            // OS の自動判定を止め、常にアプリの設定どおりにする。
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = mirrored
            previewLayer.transform = CATransform3DIdentity
        } else {
            previewLayer.transform = mirrored ? CATransform3DMakeScale(-1, 1, 1) : CATransform3DIdentity
        }
        CATransaction.commit()
    }
}
