import SwiftUI
import UIKit
import AVFoundation

enum Haptics {
    @MainActor private static let lightGen: UIImpactFeedbackGenerator = {
        let g = UIImpactFeedbackGenerator(style: .light)
        g.prepare()
        return g
    }()

    @MainActor private static let mediumGen: UIImpactFeedbackGenerator = {
        let g = UIImpactFeedbackGenerator(style: .medium)
        g.prepare()
        return g
    }()

    @MainActor private static let heavyGen: UIImpactFeedbackGenerator = {
        let g = UIImpactFeedbackGenerator(style: .heavy)
        g.prepare()
        return g
    }()

    @MainActor private static let notifyGen: UINotificationFeedbackGenerator = {
        let g = UINotificationFeedbackGenerator()
        g.prepare()
        return g
    }()

    @MainActor
    static func prepareKeypad() {
        lightGen.prepare()
        mediumGen.prepare()
    }

    @MainActor
    static func light() {
        lightGen.impactOccurred()
        lightGen.prepare()
    }

    @MainActor
    static func medium() {
        mediumGen.impactOccurred()
        mediumGen.prepare()
    }

    @MainActor
    static func heavy() {
        heavyGen.impactOccurred()
        heavyGen.prepare()
    }

    @MainActor
    static func success() {
        notifyGen.notificationOccurred(.success)
        notifyGen.prepare()
    }
}

/// 零延迟短促有力 DTMF 合成播放引擎（预热 AVAudioEngine + 内存预渲染标准 ITU-T Q.23 双频音频缓冲）：
/// - 绕过 AudioServicesPlaySystemSound 的 mediaserverd XPC 延迟与绵软长尾音；
/// - 115ms 利落时长（2.5ms 干脆起音 + 16ms 利落收尾），连按即时打断重播无拖泥带水；
/// - 非通话状态下使用 .ambient 类别，严格遵循 iPhone 静音键且不打断背景音乐。
final class DTMFTonePlayer {
    static let shared = DTMFTonePlayer()

    private let audioQueue = DispatchQueue(label: "com.echo.dtmf.engine", qos: .userInteractive)
    private let sampleRate: Double = 44100.0
    private let format: AVAudioFormat
    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private var buffers: [String: AVAudioPCMBuffer] = [:]
    private var isEngineConfigured = false
    private var needsGraphRebuild = false
    private var configObserver: NSObjectProtocol?

    private static let tonePairs: [String: (Double, Double)] = [
        "1": (697, 1209), "2": (697, 1336), "3": (697, 1477),
        "4": (770, 1209), "5": (770, 1336), "6": (770, 1477),
        "7": (852, 1209), "8": (852, 1336), "9": (852, 1477),
        "*": (941, 1209), "0": (941, 1336), "#": (941, 1477)
    ]

    private init() {
        self.format = AVAudioFormat(standardFormatWithSampleRate: 44100.0, channels: 1)!
        prebuildBuffers()
        // 监听 CallKit / 扬声器 / 耳机切换触发的音频硬件路由变更，自动重建引擎图谱确保通话中拨号音同样短促清脆
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: nil
        ) { [weak self] _ in
            guard let self else { return }
            self.audioQueue.async {
                self.needsGraphRebuild = true
            }
        }
    }

    static func warmUp() {
        shared.audioQueue.async {
            shared.ensureEngineRunning()
        }
    }

    static func play(for key: String) {
        shared.audioQueue.async {
            shared.playSync(for: key)
        }
    }

    private func prebuildBuffers() {
        let duration: Double = 0.115          // 115ms 短促干脆
        let attackTime: Double = 0.0025       // 2.5ms 极速起音，零延迟爆发感
        let releaseTime: Double = 0.016       // 16ms 利落收尾，无破音无拖尾
        let amplitude: Float = 0.45           // 饱满清晰，还原系统电话拨号音量

        let frameCount = AVAudioFrameCount(sampleRate * duration)
        let attackFrames = Int(sampleRate * attackTime)
        let releaseFrames = Int(sampleRate * releaseTime)
        let totalFrames = Int(frameCount)

        for (key, pair) in Self.tonePairs {
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { continue }
            buffer.frameLength = frameCount
            guard let channel = buffer.floatChannelData?[0] else { continue }

            let w1 = 2.0 * Double.pi * pair.0 / sampleRate
            let w2 = 2.0 * Double.pi * pair.1 / sampleRate

            for i in 0..<totalFrames {
                let env: Float
                if i < attackFrames {
                    env = Float(i) / Float(max(attackFrames, 1))
                } else if i >= totalFrames - releaseFrames {
                    env = Float(totalFrames - i) / Float(max(releaseFrames, 1))
                } else {
                    env = 1.0
                }
                let sample = Float(sin(w1 * Double(i)) + sin(w2 * Double(i))) * 0.5 * amplitude * env
                channel[i] = sample
            }
            buffers[key] = buffer
        }
    }

    private func ensureEngineRunning() {
        let session = AVAudioSession.sharedInstance()
        let inVoiceCall = (session.category == .playAndRecord)
        if !inVoiceCall {
            try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try? session.setActive(true)
        }

        if needsGraphRebuild {
            playerNode.stop()
            engine.stop()
            engine.reset()
            isEngineConfigured = false
            needsGraphRebuild = false
        }

        if !isEngineConfigured {
            if !engine.attachedNodes.contains(playerNode) {
                engine.attach(playerNode)
            }
            engine.connect(playerNode, to: engine.mainMixerNode, format: format)
            engine.mainMixerNode.outputVolume = 1.0
            engine.prepare()
            isEngineConfigured = true
        }

        // 通话态 .voiceChat AGC 增益略低，适当补偿播放增益以保持与待机键盘同样清脆有力的听感
        playerNode.volume = inVoiceCall ? 1.35 : 1.0

        if !engine.isRunning {
            do {
                try engine.start()
            } catch {
                // 若硬件路由刚切换仍未就绪，重置一次后立刻重启
                engine.stop()
                engine.reset()
                if !engine.attachedNodes.contains(playerNode) {
                    engine.attach(playerNode)
                }
                engine.connect(playerNode, to: engine.mainMixerNode, format: format)
                engine.prepare()
                try? engine.start()
            }
        }
        if !playerNode.isPlaying {
            playerNode.play()
        }
    }

    private func playSync(for key: String) {
        guard let buffer = buffers[key] else { return }
        ensureEngineRunning()
        playerNode.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        if !playerNode.isPlaying {
            playerNode.play()
        }
    }
}

/// 顶部状态栏下方弹出的液态玻璃 Toast
struct GlassToastBanner: View {
    let message: String
    let symbol: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.blue)

            Text(message)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, 20)
    }
}

/// 顶部导航栏/状态胶囊：在 Toolbar 中时完全交由系统渲染单层液态玻璃，避免玻璃叠玻璃
/// 圆点按国际通用网络延迟标准三色分级：<80ms 绿 / 80~180ms 黄 / >180ms 或 IMS 未注册 红
struct GatewayStatusPillButton: View {
    let latencyMs: Int
    let imsRegistered: Bool
    var inToolbar: Bool = false
    let action: () -> Void

    private var statusDotColor: Color {
        guard imsRegistered else { return .red }
        if latencyMs < 80 {
            return .green
        } else if latencyMs <= 180 {
            return .yellow
        } else {
            return .red
        }
    }

    var body: some View {
        if inToolbar {
            Button(action: action) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 7, height: 7)
                    Text("联通")
                        .font(.caption.weight(.semibold))
                    Text("\(latencyMs)ms")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)
            }
        } else {
            Button(action: action) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 7, height: 7)
                    Text("联通")
                        .font(.caption.weight(.semibold))
                    Text("\(latencyMs)ms")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
        }
    }
}

/// 严格对齐 iOS 27 系统电话拨号盘左下角居中 6 芒星号
struct SixSpokeAsteriskShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) * 0.48
        let angles: [Double] = [-90, -30, 30]
        for deg in angles {
            let rad = deg * .pi / 180.0
            let dx = CGFloat(cos(rad)) * radius
            let dy = CGFloat(sin(rad)) * radius
            path.move(to: CGPoint(x: center.x - dx, y: center.y - dy))
            path.addLine(to: CGPoint(x: center.x + dx, y: center.y + dy))
        }
        return path
    }
}

/// 列表行原生按压高亮按钮样式（用于含右侧独立圆钮的复合行，既保证整行按压实感又防止右侧圆钮穿透）
struct NativeRowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Color(uiColor: .systemFill) : Color.clear)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// 录音/通话波形动效
struct LiveAudioWaveformView: View {
    let isActive: Bool
    var tint: Color = .white
    var barCount: Int = 18

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.14, paused: !isActive)) { context in
            let tick = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(0..<barCount, id: \.self) { idx in
                    let wave = abs(sin(tick * 4.2 + Double(idx) * 0.65))
                    let height: CGFloat = isActive ? max(4, CGFloat(wave) * 24) : 4
                    Capsule()
                        .fill(tint.opacity(isActive ? 0.88 : 0.35))
                        .frame(width: 3, height: height)
                }
            }
            .frame(height: 26)
        }
    }
}
