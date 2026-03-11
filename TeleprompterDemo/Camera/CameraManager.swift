import AVFoundation
import Foundation
import Combine

final class CameraManager: NSObject, ObservableObject {
    let session = AVCaptureSession()
    @Published var isAuthorized = false
    @Published var authorizationFailed = false
    @Published var isRecording = false
    @Published var recordingErrorMessage: String?
    @Published var lastRecordingURL: URL?

    private let queue = DispatchQueue(label: "camera.session.queue")
    private let movieOutput = AVCaptureMovieFileOutput()
    private var hasConfiguredSession = false

    func start() {
        #if targetEnvironment(simulator)
        // Simulator camera pipeline is unstable or unavailable on some runtimes.
        isAuthorized = false
        authorizationFailed = true
        return
        #endif

        requestPermissionsIfNeeded { [weak self] videoGranted, audioGranted in
            guard let self else { return }
            DispatchQueue.main.async {
                self.isAuthorized = videoGranted
                self.authorizationFailed = !videoGranted
                if videoGranted {
                    self.configureIfNeededAndStart(includeAudio: audioGranted)
                }
            }
        }
    }

    func stop() {
        queue.async {
            if self.session.isRunning {
                self.session.stopRunning()
            }
        }
    }

    func toggleRecording() {
        isRecording ? stopRecording() : startRecording()
    }

    private func startRecording() {
        queue.async {
            guard self.isAuthorized else { return }
            guard !self.movieOutput.isRecording else { return }

            let outputURL = Self.makeRecordingURL()
            self.movieOutput.startRecording(to: outputURL, recordingDelegate: self)
        }
    }

    private func stopRecording() {
        queue.async {
            guard self.movieOutput.isRecording else { return }
            self.movieOutput.stopRecording()
        }
    }

    private func configureIfNeededAndStart(includeAudio: Bool) {
        queue.async {
            if !self.hasConfiguredSession {
                self.session.beginConfiguration()
                defer { self.session.commitConfiguration() }

                self.session.sessionPreset = .high

                if
                    let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
                    let input = try? AVCaptureDeviceInput(device: camera),
                    self.session.canAddInput(input)
                {
                    self.session.addInput(input)
                } else {
                    DispatchQueue.main.async {
                        self.authorizationFailed = true
                    }
                    return
                }

                if
                    includeAudio,
                    let microphone = AVCaptureDevice.default(for: .audio),
                    let audioInput = try? AVCaptureDeviceInput(device: microphone),
                    self.session.canAddInput(audioInput)
                {
                    self.session.addInput(audioInput)
                }

                if self.session.canAddOutput(self.movieOutput) {
                    self.session.addOutput(self.movieOutput)
                }

                self.hasConfiguredSession = true
            }

            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    private static func makeRecordingURL() -> URL {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let name = "Teleprompter-\(formatter.string(from: Date())).mov"
        return FileManager.default.temporaryDirectory.appendingPathComponent(name)
    }

    private func requestPermissionsIfNeeded(completion: @escaping (_ videoGranted: Bool, _ audioGranted: Bool) -> Void) {
        let group = DispatchGroup()
        var videoGranted = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        var audioGranted = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized

        if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
            group.enter()
            AVCaptureDevice.requestAccess(for: .video) { granted in
                videoGranted = granted
                group.leave()
            }
        }

        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            group.enter()
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                audioGranted = granted
                group.leave()
            }
        }

        group.notify(queue: .main) {
            completion(videoGranted, audioGranted)
        }
    }
}

extension CameraManager: AVCaptureFileOutputRecordingDelegate {
    nonisolated func fileOutput(
        _ output: AVCaptureFileOutput,
        didStartRecordingTo fileURL: URL,
        from connections: [AVCaptureConnection]
    ) {
        Task { @MainActor in
            self.recordingErrorMessage = nil
            self.lastRecordingURL = nil
            self.isRecording = true
        }
    }

    nonisolated func fileOutput(
        _ output: AVCaptureFileOutput,
        didFinishRecordingTo outputFileURL: URL,
        from connections: [AVCaptureConnection],
        error: (any Error)?
    ) {
        Task { @MainActor in
            self.isRecording = false
            if let error {
                self.recordingErrorMessage = error.localizedDescription
                self.lastRecordingURL = nil
                return
            }
            self.recordingErrorMessage = nil
            self.lastRecordingURL = outputFileURL
        }
    }
}
