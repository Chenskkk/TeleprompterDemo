import AVFoundation
import AVKit
import SwiftUI
import UIKit

struct PiPValidationSheet: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> PiPValidationViewController {
        PiPValidationViewController()
    }

    func updateUIViewController(_ uiViewController: PiPValidationViewController, context: Context) {}
}

final class PiPValidationViewController: UIViewController {
    private let player = AVPlayer()
    private let playerContainer = UIView()
    private let statusLabel = UILabel()
    private let playButton = UIButton(type: .system)
    private let pipButton = UIButton(type: .system)
    private var playerLayer: AVPlayerLayer?
    private var pipController: AVPictureInPictureController?
    private var statusTimer: Timer?
    private var blackVideoURL: URL?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        setupPlayer()
        setupUI()
        configureAudioSession()
        prepareLocalBlackVideo()
        refreshStatus()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        player.play()
        startStatusTimer()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        player.pause()
        statusTimer?.invalidate()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func setupPlayer() {
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspect
        playerLayer = layer
    }

    private func prepareLocalBlackVideo() {
        if let blackVideoURL {
            setPlayerItem(with: blackVideoURL)
            return
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            do {
                let url = try Self.makeBlackVideo(durationSeconds: 3)
                DispatchQueue.main.async {
                    self.blackVideoURL = url
                    self.setPlayerItem(with: url)
                }
            } catch {
                DispatchQueue.main.async {
                    self.refreshStatus()
                }
            }
        }
    }

    private func setPlayerItem(with url: URL) {
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        NotificationCenter.default.removeObserver(self, name: .AVPlayerItemDidPlayToEndTime, object: nil)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(loopCurrentItem),
            name: .AVPlayerItemDidPlayToEndTime,
            object: item
        )
        player.play()
        refreshStatus()
    }

    @objc
    private func loopCurrentItem() {
        player.seek(to: .zero)
        player.play()
    }

    private func setupUI() {
        playerContainer.translatesAutoresizingMaskIntoConstraints = false
        playerContainer.backgroundColor = .black
        playerContainer.layer.cornerRadius = 14
        playerContainer.layer.masksToBounds = true
        view.addSubview(playerContainer)

        if let layer = playerLayer {
            playerContainer.layer.addSublayer(layer)
        }

        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.numberOfLines = 0
        statusLabel.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        statusLabel.textColor = .white
        statusLabel.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        statusLabel.layer.cornerRadius = 8
        statusLabel.layer.masksToBounds = true
        view.addSubview(statusLabel)

        playButton.translatesAutoresizingMaskIntoConstraints = false
        playButton.setTitle("播放/暂停", for: .normal)
        playButton.addTarget(self, action: #selector(togglePlay), for: .touchUpInside)
        view.addSubview(playButton)

        pipButton.translatesAutoresizingMaskIntoConstraints = false
        pipButton.setTitle("手动启动 PiP", for: .normal)
        pipButton.addTarget(self, action: #selector(startPiP), for: .touchUpInside)
        view.addSubview(pipButton)

        NSLayoutConstraint.activate([
            playerContainer.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            playerContainer.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            playerContainer.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            playerContainer.heightAnchor.constraint(equalTo: playerContainer.widthAnchor, multiplier: 9.0 / 16.0),

            statusLabel.leadingAnchor.constraint(equalTo: playerContainer.leadingAnchor),
            statusLabel.trailingAnchor.constraint(equalTo: playerContainer.trailingAnchor),
            statusLabel.topAnchor.constraint(equalTo: playerContainer.bottomAnchor, constant: 12),

            playButton.leadingAnchor.constraint(equalTo: playerContainer.leadingAnchor),
            playButton.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 16),

            pipButton.trailingAnchor.constraint(equalTo: playerContainer.trailingAnchor),
            pipButton.centerYAnchor.constraint(equalTo: playButton.centerYAnchor)
        ])
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        playerLayer?.frame = playerContainer.bounds
        if pipController == nil, let layer = playerLayer, AVPictureInPictureController.isPictureInPictureSupported() {
            let controller = AVPictureInPictureController(playerLayer: layer)
            controller?.delegate = self
            pipController = controller
        }
        refreshStatus()
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {}
    }

    private func startStatusTimer() {
        statusTimer?.invalidate()
        statusTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            self?.refreshStatus()
        }
    }

    private func refreshStatus() {
        let supported = AVPictureInPictureController.isPictureInPictureSupported()
        let possible = pipController?.isPictureInPicturePossible ?? false
        let active = pipController?.isPictureInPictureActive ?? false
        let itemStatus = player.currentItem?.status.rawValue ?? -1
        let modesValue = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes")
        let modes: [String]
        if let array = modesValue as? [String] {
            modes = array
        } else if let string = modesValue as? String {
            modes = string.split(separator: " ").map(String.init)
        } else {
            modes = []
        }
        statusLabel.text = """
        PiPSupported: \(supported)
        PiPPossible: \(possible)
        PiPActive: \(active)
        PlayerItemStatus: \(itemStatus)
        UIBackgroundModes: \(modes.joined(separator: ", "))
        UIBackgroundModesRaw: \(String(describing: modesValue))
        """
    }

    @objc
    private func togglePlay() {
        if player.rate > 0 {
            player.pause()
        } else {
            player.play()
        }
        refreshStatus()
    }

    @objc
    private func startPiP() {
        guard let pipController else { return }
        if pipController.isPictureInPicturePossible {
            pipController.startPictureInPicture()
        }
        refreshStatus()
    }
}

extension PiPValidationViewController {
    private static func makeBlackVideo(durationSeconds: Double) throws -> URL {
        let width = 320
        let height = 180
        let fps: Int32 = 24
        let totalFrames = max(Int(durationSeconds * Double(fps)), 24)

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("pip-validation-black-\(UUID().uuidString).mp4")

        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 160_000,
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
            throw NSError(domain: "PiPValidation", code: -1, userInfo: [NSLocalizedDescriptionKey: "cannot add video input"])
        }
        writer.add(input)

        guard writer.startWriting() else {
            throw writer.error ?? NSError(domain: "PiPValidation", code: -2, userInfo: [NSLocalizedDescriptionKey: "startWriting failed"])
        }
        writer.startSession(atSourceTime: .zero)

        for frame in 0..<totalFrames {
            while !input.isReadyForMoreMediaData {
                usleep(1_000)
            }
            guard let pool = adaptor.pixelBufferPool else {
                throw NSError(domain: "PiPValidation", code: -3, userInfo: [NSLocalizedDescriptionKey: "pixelBufferPool unavailable"])
            }
            var out: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &out) == kCVReturnSuccess, let buffer = out else {
                throw NSError(domain: "PiPValidation", code: -4, userInfo: [NSLocalizedDescriptionKey: "create pixel buffer failed"])
            }

            CVPixelBufferLockBaseAddress(buffer, [])
            if let base = CVPixelBufferGetBaseAddress(buffer) {
                memset(base, 0, CVPixelBufferGetDataSize(buffer))
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])

            let pts = CMTime(value: CMTimeValue(frame), timescale: fps)
            if !adaptor.append(buffer, withPresentationTime: pts) {
                throw writer.error ?? NSError(domain: "PiPValidation", code: -5, userInfo: [NSLocalizedDescriptionKey: "append failed"])
            }
        }

        input.markAsFinished()
        let semaphore = DispatchSemaphore(value: 0)
        writer.finishWriting { semaphore.signal() }
        _ = semaphore.wait(timeout: .now() + 5)

        guard writer.status == .completed else {
            throw writer.error ?? NSError(domain: "PiPValidation", code: -6, userInfo: [NSLocalizedDescriptionKey: "finish failed"])
        }
        return outputURL
    }
}

extension PiPValidationViewController: AVPictureInPictureControllerDelegate {
    func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        refreshStatus()
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        refreshStatus()
    }

    func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        failedToStartPictureInPictureWithError error: Error
    ) {
        refreshStatus()
    }
}
