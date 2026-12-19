//
//  CameraManager.swift
//  MirrorCam
//
//  Created by rentaro.uejo on 2026/12/18.
//

@preconcurrency import AVFoundation
import Combine

/// カメラの検出・選択と、AVCaptureSession の開始・停止を受け持つ。
@MainActor
final class CameraManager: ObservableObject {
    enum Status: Equatable {
        case idle
        case unauthorized
        case noDevice
        case running
        case failed(String)
    }

    @Published private(set) var devices: [AVCaptureDevice] = []
    @Published private(set) var status: Status = .idle
    /// セッションの入力を差し替えるたびに増える。プレビュー側が接続を設定し直す合図に使う。
    @Published private(set) var configurationRevision = 0
    @Published var selectedDeviceID: String? {
        didSet {
            guard oldValue != selectedDeviceID else { return }
            applySelection()
        }
    }

    let session = AVCaptureSession()

    private let sessionQueue = DispatchQueue(label: "MirrorCam.session")
    // 連係カメラ（iPhone）を最優先で探し、内蔵・外付けのカメラも候補に入れる。
    private let discovery = AVCaptureDevice.DiscoverySession(
        deviceTypes: [.continuityCamera, .external, .builtInWideAngleCamera],
        mediaType: .video,
        position: .unspecified
    )
    private var devicesObservation: NSKeyValueObservation?
    private var isActive = false

    var selectedDevice: AVCaptureDevice? {
        devices.first { $0.uniqueID == selectedDeviceID }
    }

    func start() async {
        guard !isActive else { return }
        isActive = true

        guard await Self.requestAccess() else {
            status = .unauthorized
            return
        }

        devicesObservation = discovery.observe(\.devices, options: [.initial, .new]) { [weak self] discovery, _ in
            let found = discovery.devices
            Task { @MainActor in self?.updateDevices(found) }
        }
    }

    func stop() {
        isActive = false
        devicesObservation = nil
        let session = session
        sessionQueue.async {
            if session.isRunning { session.stopRunning() }
        }
    }

    private static func requestAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .video)
        default:
            return false
        }
    }

    private func updateDevices(_ found: [AVCaptureDevice]) {
        guard isActive else { return }
        // 連係カメラを先頭に並べる。
        devices = found.sorted { $0.isContinuityCamera && !$1.isContinuityCamera }

        if selectedDevice == nil {
            let preferred = devices.first { $0.isContinuityCamera }
                ?? devices.first { $0.uniqueID == AVCaptureDevice.systemPreferredCamera?.uniqueID }
                ?? devices.first
            selectedDeviceID = preferred?.uniqueID
            if preferred == nil { applySelection() }
        }
    }

    private func applySelection() {
        guard isActive else { return }
        guard let device = selectedDevice else {
            status = .noDevice
            let session = session
            sessionQueue.async {
                session.beginConfiguration()
                session.inputs.forEach { session.removeInput($0) }
                session.commitConfiguration()
                if session.isRunning { session.stopRunning() }
            }
            return
        }

        let session = session
        sessionQueue.async { [weak self] in
            let result: Status
            session.beginConfiguration()
            session.inputs.forEach { session.removeInput($0) }
            do {
                let input = try AVCaptureDeviceInput(device: device)
                if session.canAddInput(input) {
                    session.addInput(input)
                    if session.canSetSessionPreset(.high) { session.sessionPreset = .high }
                    result = .running
                } else {
                    result = .failed("このカメラは使用できません。")
                }
            } catch {
                result = .failed(error.localizedDescription)
            }
            session.commitConfiguration()
            if result == .running, !session.isRunning { session.startRunning() }

            Task { @MainActor in
                guard let self, self.isActive else { return }
                self.status = result
                self.configurationRevision += 1
            }
        }
    }
}
