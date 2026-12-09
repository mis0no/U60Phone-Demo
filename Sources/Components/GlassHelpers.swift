import SwiftUI
import UIKit
import AudioToolbox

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

enum DTMFTonePlayer {
    private static let audioQueue = DispatchQueue(label: "com.u60phone.dtmf", qos: .userInteractive)

    static func play(for key: String) {
        let soundID: SystemSoundID
        switch key {
        case "0": soundID = 1200
        case "1": soundID = 1201
        case "2": soundID = 1202
        case "3": soundID = 1203
        case "4": soundID = 1204
        case "5": soundID = 1205
        case "6": soundID = 1206
        case "7": soundID = 1207
        case "8": soundID = 1208
        case "9": soundID = 1209
        case "*": soundID = 1210
        case "#": soundID = 1211
        default: soundID = 1104
        }
        // 异步触发系统 DTMF 音效，避免主线程 120Hz 渲染被 AudioToolbox 同步阻塞
        audioQueue.async {
            AudioServicesPlaySystemSound(soundID)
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
        .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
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
