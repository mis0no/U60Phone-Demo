import SwiftUI
import UIKit
import AudioToolbox

enum Haptics {
    @MainActor
    static func light() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    @MainActor
    static func medium() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    @MainActor
    static func heavy() {
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    }

    @MainActor
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

enum DTMFTonePlayer {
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
        AudioServicesPlaySystemSound(soundID)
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
                .foregroundStyle(.green)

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

/// 顶部导航栏右侧轻量级 U60 Pro 信号状态胶囊
struct GatewayStatusPillButton: View {
    let latencyMs: Int
    let imsRegistered: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Circle()
                    .fill(imsRegistered ? Color.green : Color.orange)
                    .frame(width: 7, height: 7)
                Text("联通")
                    .font(.caption.weight(.semibold))
                Text("\(latencyMs)ms")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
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
