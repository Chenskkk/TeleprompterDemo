import AVFoundation
import AVKit
import Combine
import SwiftUI
import UIKit

final class TeleprompterPiPManager: NSObject, ObservableObject {
    @Published var isPiPActive = false
    @Published var statusMessage: String?
    @Published var isPreparing = false
    @Published var isInlineTestVisible = false

    private let player = AVPlayer()
    private let playerLayer = AVPlayerLayer()
    private var pipController: AVPictureInPictureController?
    private var pipPossibleObservation: NSKeyValueObservation?
    private var itemStatusObservation: NSKeyValueObservation?
    private let renderQueue = DispatchQueue(label: "teleprompter.pip.render")
    private var cachedBlackVideoURL: URL?
    private var pendingStart = false
    private let validationStreamURL = URL(string: "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_ts/master.m3u8")

    override init() {
        super.init()
        playerLayer.player = player
        playerLayer.videoGravity = .resizeAspect
        player.isMuted = true
        player.actionAtItemEnd = .none

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(loopPlayer),
            name: .AVPlayerItemDidPlayToEndTime,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        pipPossibleObservation?.invalidate()
        itemStatusObservation?.invalidate()
    }

    func attach(to view: UIView) {
        if playerLayer.superlayer !== view.layer {
            playerLayer.removeFromSuperlayer()
            view.layer.addSublayer(playerLayer)
        }
        playerLayer.frame = view.bounds
        _ = ensureControllerIfNeeded()
    }

    func updateFrame(_ frame: CGRect) {
        playerLayer.frame = frame
    }

    func startBlackVideoPiP() {
        #if targetEnvironment(simulator)
        statusMessage = "模拟器不支持可靠 PiP 验证，请用真机"
        return
        #else
        if isPreparing {
            statusMessage = "PiP 资源准备中..."
            return
        }

        isPreparing = true
        isInlineTestVisible = true
        statusMessage = "正在准备 PiP 测试窗..."

        // Ensure host view is mounted in window before creating PiP controller.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self else { return }
            guard let controller = self.ensureControllerIfNeeded() else {
                self.isPreparing = false
                self.statusMessage = "PiP 初始化失败"
                return
            }

            if let validationStreamURL = self.validationStreamURL {
                self.isPreparing = false
                self.statusMessage = "正在加载 PiP 验证流..."
                self.startPlaybackAndPiP(url: validationStreamURL, controller: controller, allowFallback: true)
                return
            }

            if let url = self.cachedBlackVideoURL {
                self.isPreparing = false
                self.startPlaybackAndPiP(url: url, controller: controller, allowFallback: false)
                return
            }

            self.statusMessage = "正在生成黑色视频..."
            self.renderQueue.async { [weak self] in
                guard let self else { return }
                do {
                    let url = try Self.makeBlackVideo(durationSeconds: 2)
                    DispatchQueue.main.async {
                        self.isPreparing = false
                        self.cachedBlackVideoURL = url
                        self.startPlaybackAndPiP(url: url, controller: controller, allowFallback: false)
                    }
                } catch {
                    DispatchQueue.main.async {
                        self.isPreparing = false
                        self.statusMessage = "黑色视频生成失败：\(error.localizedDescription)"
                    }
                }
            }
        }
        #endif
    }

    func stopPiP() {
        pendingStart = false
        if pipController?.isPictureInPictureActive == true {
            pipController?.stopPictureInPicture()
        }
        player.pause()
        isPiPActive = false
        isInlineTestVisible = false
        statusMessage = "PiP 已停止"
    }

    func stop() {
        stopPiP()
    }

    @objc
    private func loopPlayer() {
        player.seek(to: .zero)
        player.play()
    }

    @discardableResult
    private func ensureControllerIfNeeded() -> AVPictureInPictureController? {
        if let controller = pipController {
            return controller
        }

        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            statusMessage = "当前设备不支持画中画"
            return nil
        }

        guard let controller = AVPictureInPictureController(playerLayer: playerLayer) else {
            statusMessage = "PiP 控制器创建失败"
            return nil
        }

        controller.delegate = self
        controller.canStartPictureInPictureAutomaticallyFromInline = false
        pipController = controller
        pipPossibleObservation = controller.observe(\.isPictureInPicturePossible, options: [.new]) { [weak self] controller, _ in
            guard let self else { return }
            guard self.pendingStart else { return }
            guard controller.isPictureInPicturePossible else { return }
            self.statusMessage = "PiP 已就绪，正在启动..."
            controller.startPictureInPicture()
        }
        return controller
    }

    private func startPlaybackAndPiP(url: URL, controller: AVPictureInPictureController, allowFallback: Bool) {
        configureAudioSessionForPiP()

        let item = AVPlayerItem(url: url)
        itemStatusObservation?.invalidate()
        player.replaceCurrentItem(with: item)
        player.seek(to: .zero)
        pendingStart = true
        statusMessage = "正在准备播放器..."

        itemStatusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            guard let self else { return }
            switch item.status {
            case .readyToPlay:
                self.player.play()
                self.statusMessage = "正在尝试启动 PiP..."
                self.retryStart(controller: controller, remaining: 30)
            case .failed:
                self.pendingStart = false
                if allowFallback {
                    self.statusMessage = "测试源加载失败：\(item.error?.localizedDescription ?? "unknown")，回退本地黑视频..."
                    self.startLocalBlackVideoFallback(controller: controller)
                } else {
                    self.statusMessage = "视频加载失败：\(item.error?.localizedDescription ?? "unknown")"
                }
            case .unknown:
                break
            @unknown default:
                break
            }
        }
    }

    private func retryStart(controller: AVPictureInPictureController, remaining: Int) {
        guard pendingStart else { return }
        guard remaining > 0 else {
            pendingStart = false
            statusMessage = "PiP 未就绪，启动失败"
            return
        }

        if controller.isPictureInPicturePossible {
            statusMessage = "正在启动 PiP..."
            controller.startPictureInPicture()
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.retryStart(controller: controller, remaining: remaining - 1)
        }
    }

    private func configureAudioSessionForPiP() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            statusMessage = "音频会话配置失败：\(error.localizedDescription)"
        }
    }

    private func startLocalBlackVideoFallback(controller: AVPictureInPictureController) {
        if let url = cachedBlackVideoURL {
            startPlaybackAndPiP(url: url, controller: controller, allowFallback: false)
            return
        }
        isPreparing = true
        renderQueue.async { [weak self] in
            guard let self else { return }
            do {
                let url = try Self.makeBlackVideo(durationSeconds: 2)
                DispatchQueue.main.async {
                    self.isPreparing = false
                    self.cachedBlackVideoURL = url
                    self.startPlaybackAndPiP(url: url, controller: controller, allowFallback: false)
                }
            } catch {
                DispatchQueue.main.async {
                    self.isPreparing = false
                    self.statusMessage = "黑色视频生成失败：\(error.localizedDescription)"
                }
            }
        }
    }

    private static func makeBlackVideo(durationSeconds: Double) throws -> URL {
        let width = 320
        let height = 180
        let fps: Int32 = 24
        let totalFrames = max(Int(durationSeconds * Double(fps)), 24)

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("pip-black-\(UUID().uuidString).mp4")

        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 180_000,
                AVVideoMaxKeyFrameIntervalKey: fps
            ]
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false

        let attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: attributes
        )

        guard writer.canAdd(input) else {
            throw NSError(domain: "PiP", code: -101, userInfo: [NSLocalizedDescriptionKey: "无法添加视频轨道"])
        }
        writer.add(input)

        guard writer.startWriting() else {
            throw writer.error ?? NSError(domain: "PiP", code: -102, userInfo: [NSLocalizedDescriptionKey: "开始写入失败"])
        }
        writer.startSession(atSourceTime: .zero)

        for frame in 0..<totalFrames {
            while !input.isReadyForMoreMediaData {
                usleep(1_000)
            }
            guard let pool = adaptor.pixelBufferPool else {
                throw NSError(domain: "PiP", code: -103, userInfo: [NSLocalizedDescriptionKey: "像素缓冲池不可用"])
            }
            var out: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &out) == kCVReturnSuccess, let buffer = out else {
                throw NSError(domain: "PiP", code: -104, userInfo: [NSLocalizedDescriptionKey: "创建像素缓冲失败"])
            }

            CVPixelBufferLockBaseAddress(buffer, [])
            if let base = CVPixelBufferGetBaseAddress(buffer) {
                memset(base, 0, CVPixelBufferGetDataSize(buffer))
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])

            let pts = CMTime(value: CMTimeValue(frame), timescale: fps)
            if !adaptor.append(buffer, withPresentationTime: pts) {
                throw writer.error ?? NSError(domain: "PiP", code: -105, userInfo: [NSLocalizedDescriptionKey: "写入帧失败"])
            }
        }

        input.markAsFinished()
        let semaphore = DispatchSemaphore(value: 0)
        writer.finishWriting { semaphore.signal() }
        _ = semaphore.wait(timeout: .now() + 4)

        guard writer.status == .completed else {
            throw writer.error ?? NSError(domain: "PiP", code: -106, userInfo: [NSLocalizedDescriptionKey: "导出失败"])
        }
        return outputURL
    }
}

extension TeleprompterPiPManager: AVPictureInPictureControllerDelegate {
    func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        isPiPActive = true
        pendingStart = false
        statusMessage = "已进入 PiP"
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        isPiPActive = false
        pendingStart = false
        player.pause()
        isInlineTestVisible = false
        statusMessage = "PiP 已停止"
    }

    func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        failedToStartPictureInPictureWithError error: Error
    ) {
        isPiPActive = false
        pendingStart = false
        statusMessage = "PiP 启动失败：\(error.localizedDescription)"
    }
}

struct PiPPlayerHostView: UIViewRepresentable {
    @ObservedObject var manager: TeleprompterPiPManager

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .black
        manager.attach(to: view)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        manager.attach(to: uiView)
        manager.updateFrame(uiView.bounds)
    }
}
