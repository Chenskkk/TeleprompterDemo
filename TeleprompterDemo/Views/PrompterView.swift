import SwiftUI
import Combine

struct PrompterView: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var store: ScriptStore
    @StateObject private var camera = CameraManager()
    @StateObject private var pipManager = TeleprompterPiPManager()

    @State private var offset: CGFloat = 0
    @State private var playing = false
    @State private var mirrored = false
    @State private var showCamera = true
    @State private var speed: CGFloat = 32
    @State private var fontSize: CGFloat = 40
    @State private var lineSpacing: CGFloat = 14
    @State private var showControlPanel = true
    @State private var helperMessage: String?

    var body: some View {
        ZStack {
            backgroundLayer
            readingFocusLayer
            PiPPlayerHostView(manager: pipManager)
                .frame(width: 1, height: 1)
                .opacity(0.01)
                .allowsHitTesting(false)

            VStack(spacing: 16) {
                topStatusBar
                Spacer()
                if showControlPanel {
                    controlPanel
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

        }
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.22)) {
                showControlPanel.toggle()
            }
        }
        .onReceive(timer) { _ in
            guard playing else { return }
            offset += speed / 60
        }
        .onChange(of: store.selectedScriptID) { _, _ in
            offset = 0
            playing = false
        }
        .onAppear {
            if showCamera {
                camera.start()
            }
        }
        .onDisappear {
            camera.stop()
            pipManager.stop()
        }
        .onChange(of: showCamera) { _, enabled in
            if enabled {
                camera.start()
            } else {
                camera.stop()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase != .active else { return }
            // Avoid scrolling text snapshots while app moves to background/inactive states.
            playing = false
            helperMessage = nil
        }
        .onChange(of: pipManager.statusMessage) { _, message in
            guard let message else { return }
            helperMessage = message
        }
    }

    private var timer: Publishers.Autoconnect<Timer.TimerPublisher> {
        Timer.publish(every: 1 / 60, on: .main, in: .common).autoconnect()
    }

    private var cameraUnavailableMessage: String {
        #if targetEnvironment(simulator)
        return "模拟器不支持相机预览和录制"
        #else
        return "未开启相机权限，请前往系统设置允许访问"
        #endif
    }

    private var backgroundLayer: some View {
        ZStack {
            if showCamera, camera.isAuthorized {
                CameraPreviewView(session: camera.session)
                    .ignoresSafeArea()
            } else {
                LinearGradient(
                    colors: [Color(red: 0.12, green: 0.14, blue: 0.19), Color(red: 0.05, green: 0.06, blue: 0.08)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
            }

            LinearGradient(
                colors: [Color.black.opacity(0.66), Color.black.opacity(0.12), Color.black.opacity(0.72)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
    }

    private var readingFocusLayer: some View {
        GeometryReader { geometry in
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color.black.opacity(0.17))
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                    )
                    .frame(width: geometry.size.width - 20, height: geometry.size.height * 0.62)
                    .position(x: geometry.size.width / 2, y: geometry.size.height * 0.47)

                prompterText
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.horizontal, 24)
                    .padding(.top, 90)
            }
        }
    }

    private var prompterText: some View {
        Group {
            if let script = store.selectedScript {
                Text(script.content)
                    .font(.system(size: fontSize, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineSpacing(lineSpacing)
                    .tracking(0.3)
                    .scaleEffect(x: mirrored ? -1 : 1, y: 1, anchor: .center)
                    .offset(y: -offset)
                    .shadow(color: .black.opacity(0.75), radius: 6, x: 0, y: 2)
            } else {
                Text("请先在稿件页新建内容")
                    .font(.system(size: 22, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.top, 100)
            }
        }
    }

    private var topStatusBar: some View {
        HStack(spacing: 10) {
            if camera.isRecording {
                Label("REC", systemImage: "record.circle.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.red.opacity(0.9), in: Capsule())
            }

            Text(store.selectedScript?.title ?? "未选择稿件")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(1)

            Spacer()

            if camera.authorizationFailed {
                Text(cameraUnavailableMessage)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.88))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color.black.opacity(0.45), in: Capsule())
            }

        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(.ultraThinMaterial, in: Capsule())
    }

    private var controlPanel: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    playing.toggle()
                } label: {
                    Label(playing ? "暂停" : "开始", systemImage: playing ? "pause.fill" : "play.fill")
                }
                .buttonStyle(PrompterPrimaryButtonStyle(active: playing))

                Button {
                    camera.toggleRecording()
                } label: {
                    Label(camera.isRecording ? "停止录制" : "开始录制", systemImage: camera.isRecording ? "stop.fill" : "record.circle")
                }
                .buttonStyle(PrompterPrimaryButtonStyle(active: camera.isRecording, tint: .red))

                Button {
                    offset = 0
                    playing = false
                } label: {
                    Label("重置", systemImage: "gobackward")
                }
                .buttonStyle(PrompterPrimaryButtonStyle(active: false, tint: .gray))

                Button {
                    togglePiP()
                } label: {
                    Label(
                        pipManager.isPiPActive ? "停止PiP" : "启动PiP",
                        systemImage: pipManager.isPiPActive ? "pip.exit" : "pip.enter"
                    )
                }
                .buttonStyle(PrompterPrimaryButtonStyle(active: pipManager.isPiPActive, tint: .orange))

                Button {
                    openDouyinCamera()
                } label: {
                    Label("去抖音拍", systemImage: "camera.fill")
                }
                .buttonStyle(PrompterPrimaryButtonStyle(active: false, tint: .green))
            }

            HStack(spacing: 14) {
                Toggle(isOn: $mirrored) {
                    Text("镜像")
                }
                .toggleStyle(.switch)
                .foregroundStyle(.white)

                Toggle(isOn: $showCamera) {
                    Text("相机")
                }
                .toggleStyle(.switch)
                .foregroundStyle(.white)

                if let url = camera.lastRecordingURL {
                    ShareLink(item: url) {
                        Label("导出", systemImage: "square.and.arrow.up")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }
            }

            HStack(spacing: 8) {
                Text("速度")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 40, alignment: .leading)
                Slider(value: $speed, in: 8...140)
                Text("\(Int(speed))")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.95))
                    .monospacedDigit()
                    .frame(width: 40, alignment: .trailing)
            }

            HStack(spacing: 8) {
                Text("字号")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 40, alignment: .leading)
                Slider(value: $fontSize, in: 20...72)
                Text("\(Int(fontSize))")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.95))
                    .monospacedDigit()
                    .frame(width: 40, alignment: .trailing)
            }

            if let message = camera.recordingErrorMessage {
                Text("录制失败：\(message)")
                    .font(.caption)
                    .foregroundStyle(.red.opacity(0.95))
            }

            if let message = helperMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.82))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.15), lineWidth: 1)
                )
        )
    }

    private func togglePiP() {
        if pipManager.isPiPActive {
            pipManager.stopPiP()
            return
        }
        if camera.isRecording {
            camera.toggleRecording()
        }
        if showCamera {
            showCamera = false
        }
        camera.stop()
        helperMessage = "正在启动 PiP..."
        pipManager.startBlackVideoPiP()
    }

    private func openDouyinCamera() {
        let candidates = [
            "snssdk1128://",
            "aweme://",
            "douyin://"
        ]
        openNextScheme(candidates, index: 0)
    }

    private func openNextScheme(_ schemes: [String], index: Int) {
        guard index < schemes.count else {
            helperMessage = "未检测到抖音 App，可先安装抖音再试"
            return
        }
        guard let url = URL(string: schemes[index]) else {
            openNextScheme(schemes, index: index + 1)
            return
        }
        openURL(url) { accepted in
            if accepted {
                helperMessage = "已尝试打开抖音。iOS 不支持本应用把提词层悬浮到其他 App 之上。"
            } else {
                openNextScheme(schemes, index: index + 1)
            }
        }
    }
}

private struct PrompterPrimaryButtonStyle: ButtonStyle {
    let active: Bool
    var tint: Color = .blue

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(active ? tint.opacity(0.9) : Color.white.opacity(0.15))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.78 : 1)
    }
}
