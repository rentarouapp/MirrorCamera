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
    let videoSize: CGSize?
    @Binding var zoom: CGFloat

    func makeNSView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        return view
    }

    func updateNSView(_ nsView: PreviewView, context: Context) {
        nsView.setMirrored(isMirrored)
        nsView.videoSize = videoSize
        nsView.onZoomChange = { zoom = $0 }
        nsView.setZoom(zoom, animated: true)
    }
}

/// 拡大率の範囲と、ボタン・キー操作での刻み。
enum Zoom {
    static let range: ClosedRange<CGFloat> = 1...5
    static let step: CGFloat = 1.25

    static func clamped(_ value: CGFloat) -> CGFloat {
        let value = min(max(value, range.lowerBound), range.upperBound)
        // 計算の誤差で等倍に戻りきらないのを防ぐ。
        return abs(value - 1) < 0.01 ? 1 : value
    }
}

final class PreviewView: NSView {
    let previewLayer = AVCaptureVideoPreviewLayer()
    /// ピンチなど、ビュー側の操作で拡大率が変わったときに呼ぶ。
    var onZoomChange: ((CGFloat) -> Void)?
    private(set) var zoom: CGFloat = 1
    /// ビューの中央に映す、映像内の位置（0〜1）。
    private var center = CGPoint(x: 0.5, y: 0.5)
    var videoSize: CGSize? {
        didSet {
            guard oldValue != videoSize else { return }
            scheduleWindowFit()
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer = CALayer()
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.masksToBounds = true
        previewLayer.videoGravity = .resizeAspect
        layer?.addSublayer(previewLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        updatePreviewFrame(animated: false)
    }

    // MARK: - ズーム

    /// anchor（ビュー座標）に映っているものが動かないように拡大・縮小する。省略時は中央。
    func setZoom(_ newValue: CGFloat, anchor: CGPoint? = nil, animated: Bool = false) {
        let newZoom = Zoom.clamped(newValue)
        guard newZoom != zoom else { return }
        if let anchor, bounds.width > 0, bounds.height > 0 {
            let dx = (anchor.x - bounds.midX) / bounds.width
            let dy = (anchor.y - bounds.midY) / bounds.height
            center.x += dx / zoom - dx / newZoom
            center.y += dy / zoom - dy / newZoom
        }
        zoom = newZoom
        updatePreviewFrame(animated: animated)
    }

    private func pan(dx: CGFloat, dy: CGFloat) {
        guard zoom > 1, bounds.width > 0, bounds.height > 0 else { return }
        center.x -= dx / (bounds.width * zoom)
        center.y -= dy / (bounds.height * zoom)
        updatePreviewFrame(animated: false)
    }

    private func updatePreviewFrame(animated: Bool) {
        // 映像の外側が見えない範囲に収める。
        let margin = 0.5 / zoom
        center.x = min(max(center.x, margin), 1 - margin)
        center.y = min(max(center.y, margin), 1 - margin)

        let size = CGSize(width: bounds.width * zoom, height: bounds.height * zoom)
        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        CATransaction.setAnimationDuration(0.15)
        previewLayer.frame = CGRect(
            x: bounds.midX - center.x * size.width,
            y: bounds.midY - center.y * size.height,
            width: size.width,
            height: size.height
        )
        CATransaction.commit()
    }

    private func zoomByGesture(to value: CGFloat, event: NSEvent, animated: Bool = false) {
        setZoom(value, anchor: convert(event.locationInWindow, from: nil), animated: animated)
        onZoomChange?(zoom)
    }

    /// ピンチ
    override func magnify(with event: NSEvent) {
        zoomByGesture(to: zoom * (1 + event.magnification), event: event)
    }

    /// 2本指のダブルタップ
    override func smartMagnify(with event: NSEvent) {
        zoomByGesture(to: zoom > 1 ? 1 : 2, event: event, animated: true)
    }

    /// トラックパッドの2本指スクロールは移動、マウスのホイールと ⌘ + スクロールはズーム。
    override func scrollWheel(with event: NSEvent) {
        let isPrecise = event.hasPreciseScrollingDeltas
        if isPrecise, !event.modifierFlags.contains(.command) {
            pan(dx: event.scrollingDeltaX, dy: -event.scrollingDeltaY)
        } else {
            zoomByGesture(to: zoom * exp(event.scrollingDeltaY * (isPrecise ? 0.01 : 0.1)), event: event)
        }
    }

    override var mouseDownCanMoveWindow: Bool { false }

    /// ダブルクリックで2倍と等倍を切り替える。
    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            zoomByGesture(to: zoom > 1 ? 1 : 2, event: event, animated: true)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        pan(dx: event.deltaX, dy: -event.deltaY)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        scheduleWindowFit()
    }

    /// SwiftUI の更新中にウィンドウの大きさを変えないよう、次のループで行う。
    private func scheduleWindowFit() {
        DispatchQueue.main.async { [weak self] in self?.fitWindowToVideo() }
    }

    /// 黒い帯が出ないよう、ウィンドウの縦横比を映像に固定する。
    private func fitWindowToVideo() {
        guard let window, let videoSize else { return }
        // タイトルバーを除いた部分だけを縦横比の対象にする。
        window.styleMask.remove(.fullSizeContentView)
        window.contentAspectRatio = videoSize
        guard !window.styleMask.contains(.fullScreen) else { return }

        let ratio = videoSize.width / videoSize.height
        let oldFrame = window.frame
        let chrome = window.frameRect(forContentRect: .zero).height
        var width = window.contentRect(forFrameRect: oldFrame).width
        let visible = window.screen?.visibleFrame
        if let visible {
            width = min(width, visible.width, (visible.height - chrome) * ratio)
        }
        var frame = window.frameRect(
            forContentRect: NSRect(x: 0, y: 0, width: width.rounded(), height: (width / ratio).rounded())
        )
        // 左上の位置を保ち、画面の下にはみ出す分だけ上げる。
        frame.origin = NSPoint(x: oldFrame.minX, y: oldFrame.maxY - frame.height)
        if let visible { frame.origin.y = max(frame.origin.y, visible.minY) }
        window.setFrame(frame, display: true)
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
