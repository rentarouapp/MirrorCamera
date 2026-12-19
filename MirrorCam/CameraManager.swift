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
    /// 映像の縦横の画素数。ウィンドウの縦横比を合わせるのに使う。
    @Published private(set) var videoSize: CGSize?
    @Published private(set) var isCenterStageEnabled = true
    /// 選択中のカメラ（の現在の形式）がセンターフレームに対応しているか。
    @Published private(set) var isCenterStageSupported = false
    @Published private(set) var selectedDeviceID: String? {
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
    private var formatObservation: AnyCancellable?
    private var centerStageObserver: CenterStageObserver?
    private var isActive = false
    /// 開始（再開）後、まだセッションを構成していないかどうか。
    private var needsConfiguration = false

    var selectedDevice: AVCaptureDevice? {
        devices.first { $0.uniqueID == selectedDeviceID }
    }

    func start() async {
        guard !isActive else { return }
        isActive = true
        needsConfiguration = true

        guard await Self.requestAccess() else {
            status = .unauthorized
            return
        }
        // 許可を待つ間にウィンドウが閉じられていたら、何もしない。
        guard isActive else { return }

        setUpCenterStage()

        // 映像の形式は、開始後に決まったり途中で変わったりするので、そのつど反映する。
        formatObservation = NotificationCenter.default
            .publisher(for: AVCaptureInput.Port.formatDescriptionDidChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                guard let port = notification.object as? AVCaptureInput.Port else { return }
                MainActor.assumeIsolated { self?.updateVideoSize(from: port) }
            }

        devicesObservation = discovery.observe(\.devices, options: [.initial, .new]) { [weak self] discovery, _ in
            let found = discovery.devices
            Task { @MainActor in self?.updateDevices(found) }
        }
    }

    func stop() {
        isActive = false
        devicesObservation = nil
        formatObservation = nil
        let session = session
        sessionQueue.async {
            if session.isRunning { session.stopRunning() }
        }
    }

    /// ユーザーがカメラを選んだとき。次回の起動でも優先するよう記憶する。
    func selectDevice(id: String?) {
        guard let id, devices.contains(where: { $0.uniqueID == id }) else { return }
        UserDefaults.standard.set(id, forKey: AppSettings.lastSelectedCameraIDKey)
        selectedDeviceID = id
    }

    func setCenterStageEnabled(_ enabled: Bool) {
        // 制御モードが .user のままで設定すると例外になる。
        guard AVCaptureDevice.centerStageControlMode != .user else { return }
        AVCaptureDevice.isCenterStageEnabled = enabled
        centerStageDidChange(enabled)
    }

    /// 前回の設定（初回はオン）を反映し、以後は OS 側での切り替えにも追従する。
    private func setUpCenterStage() {
        guard centerStageObserver == nil else { return }
        AVCaptureDevice.centerStageControlMode = .cooperative
        let saved = UserDefaults.standard.object(forKey: AppSettings.isCenterStageEnabledKey) as? Bool
        setCenterStageEnabled(saved ?? true)
        centerStageObserver = CenterStageObserver { [weak self] in
            Task { @MainActor in self?.centerStageDidChange(AVCaptureDevice.isCenterStageEnabled) }
        }
    }

    private func centerStageDidChange(_ enabled: Bool) {
        isCenterStageEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: AppSettings.isCenterStageEnabledKey)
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

        // 前回選んだカメラがあれば優先する。あとから見つかったときも、そちらに切り替える。
        // 手動で選ぶと必ず記憶されるので、自動で選んだカメラから切り替わるだけになる。
        let remembered = UserDefaults.standard.string(forKey: AppSettings.lastSelectedCameraIDKey)
        let preferred = devices.first { $0.uniqueID == remembered }
            ?? selectedDevice
            ?? devices.first { $0.isContinuityCamera }
            ?? devices.first { $0.uniqueID == AVCaptureDevice.systemPreferredCamera?.uniqueID }
            ?? devices.first

        if selectedDeviceID != preferred?.uniqueID {
            selectedDeviceID = preferred?.uniqueID
        } else if needsConfiguration || preferred == nil {
            // ウィンドウを開き直したとき（同じカメラで再開する）と、カメラが1台もないとき。
            applySelection()
        }
    }

    private func updateVideoSize(from port: AVCaptureInput.Port) {
        guard isActive, port.mediaType == .video,
              let input = port.input as? AVCaptureDeviceInput,
              input.device.uniqueID == selectedDeviceID,
              let format = port.formatDescription else { return }
        setVideoSize(from: format)
        isCenterStageSupported = input.device.activeFormat.isCenterStageSupported
    }

    private func setVideoSize(from format: CMFormatDescription) {
        let size = CMVideoFormatDescriptionGetPresentationDimensions(
            format, usePixelAspectRatio: true, useCleanAperture: true
        )
        guard size.width > 0, size.height > 0, size != videoSize else { return }
        videoSize = size
    }

    private func applySelection() {
        guard isActive else { return }
        needsConfiguration = false
        guard let device = selectedDevice else {
            status = .noDevice
            isCenterStageSupported = false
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
                if result == .running, self.selectedDeviceID == device.uniqueID {
                    self.setVideoSize(from: device.activeFormat.formatDescription)
                    self.isCenterStageSupported = device.activeFormat.isCenterStageSupported
                }
                self.configurationRevision += 1
            }
        }
    }
}

/// センターフレームの設定は AVCaptureDevice のクラスプロパティなので、クラス自体を KVO で監視する。
private final class CenterStageObserver: NSObject {
    private static let keyPath = "centerStageEnabled"
    private let onChange: () -> Void

    init(onChange: @escaping () -> Void) {
        self.onChange = onChange
        super.init()
        (AVCaptureDevice.self as AnyObject).addObserver(self, forKeyPath: Self.keyPath, options: [], context: nil)
    }

    deinit {
        (AVCaptureDevice.self as AnyObject).removeObserver(self, forKeyPath: Self.keyPath)
    }

    override func observeValue(
        forKeyPath keyPath: String?,
        of object: Any?,
        change: [NSKeyValueChangeKey: Any]?,
        context: UnsafeMutableRawPointer?
    ) {
        onChange()
    }
}
