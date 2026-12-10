import SwiftUI
import UIKit

struct CallDetailView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    let record: CallRecord

    @State private var isPlayingAudio = false
    @State private var playbackProgress: Double = 0.0
    @State private var playbackRate: Double = 1.0
    @State private var playbackTask: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                // 顶部按 iPhone 18 Pro 实测 225×225pt 原生大头像（无图/陌生来电采用透明液态玻璃圆盘），下方信息保持上一版不变
                VStack(spacing: 12) {
                    callDetailHeroAvatar

                    Text(record.displayName)
                        .font(.title.weight(.bold))
                        .padding(.top, 4)

                    Text("\(record.phoneNumber) · \(record.region)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    GlassEffectContainer(spacing: 16) {
                        HStack(spacing: 16) {
                            quickActionButton(title: "信息", symbol: "message.fill") {
                                _ = store.startOrOpenConversation(recipient: record.phoneNumber, initialText: "")
                                store.selectedTab = .messages
                                store.showToast("已切换到与「\(record.displayName)」的短信", symbol: "message.fill")
                            }
                            quickActionButton(title: "呼叫", symbol: "phone.fill") {
                                store.startOutgoingCall(
                                    name: record.displayName,
                                    number: record.phoneNumber,
                                    region: record.region
                                )
                            }
                            quickActionButton(title: "复制", symbol: "doc.on.doc.fill") {
                                UIPasteboard.general.string = record.phoneNumber
                                Haptics.success()
                                store.showToast("已复制号码 \(record.phoneNumber)")
                            }
                            quickActionButton(title: "网关", symbol: "antenna.radiowaves.left.and.right") {
                                store.showingDeviceSheet = true
                            }
                        }
                    }
                    .padding(.top, 6)
                }
                .padding(.top, 8)

                // 通话元数据卡片
                VStack(alignment: .leading, spacing: 12) {
                    Text(NativeTimeFormatter.detailDateTime(for: record.date))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)

                    HStack {
                        Label(directionLabel, systemImage: directionSymbol)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(record.direction == .missed ? .red : .primary)
                        Spacer()
                        Text(record.formattedDuration)
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }

                    Divider()

                    HStack {
                        Text("呼叫线路")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("中国联通 VoLTE · 家中 U60 Pro")
                            .font(.subheadline.weight(.medium))
                    }
                }
                .padding(16)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .padding(.horizontal, 16)

                // 录音播放器 + AI 摘要 + 逐句转写
                if record.hasRecording {
                    recordingCard
                        .padding(.horizontal, 16)
                }
            }
            .padding(.bottom, 32)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .scrollEdgeEffectStyle(.soft, for: .top)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            playbackTask?.cancel()
            isPlayingAudio = false
        }
    }

    @ViewBuilder
    private var callDetailHeroAvatar: some View {
        let matchedContact = store.contact(matching: record.phoneNumber)
        let glassTint = Color(red: 0.349, green: 0.357, blue: 0.451)
            .opacity(colorScheme == .dark ? 0.28 : 0.72)

        if let matchedContact, let data = matchedContact.avatarImageData, let uiImage = UIImage(data: data) {
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFill()
                .frame(width: 225, height: 225)
                .clipShape(RoundedRectangle(cornerRadius: 50, style: .continuous))
        } else if let matchedContact {
            ZStack {
                Text(matchedContact.resolvedMonogram)
                    .font(.system(size: 92, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.94))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .padding(.horizontal, 20)
            }
            .frame(width: 225, height: 225)
            .glassEffect(.clear.tint(glassTint), in: .circle)
        } else {
            // 陌生来电：严格复刻 iPhone 18 Pro 原生 225pt 圆形透明液态玻璃 + 白色人物剪影
            ZStack {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .scaledToFit()
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .clear)
                    .frame(width: 214, height: 214)
            }
            .frame(width: 225, height: 225)
            .glassEffect(.clear.tint(glassTint), in: .circle)
        }
    }

    private var recordingCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("通话录音与端侧转写", systemImage: "waveform.mid")
                    .font(.headline)
                    .foregroundStyle(.blue)
                Spacer()
                Button {
                    cycleRate()
                } label: {
                    Text("\(playbackRate == 1.0 ? "1x" : String(format: "%.1fx", playbackRate))")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .capsule)
            }

            // 模拟原生语音备忘录/通话录音播放条
            HStack(spacing: 14) {
                Button {
                    togglePlayback()
                } label: {
                    Image(systemName: isPlayingAudio ? "pause.fill" : "play.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.tint(.blue).interactive(), in: .circle)

                VStack(alignment: .leading, spacing: 6) {
                    LiveAudioWaveformView(isActive: isPlayingAudio, tint: .blue, barCount: 22)
                    ProgressView(value: playbackProgress)
                        .tint(.blue)
                    HStack {
                        Text(NativeTimeFormatter.timerString(seconds: Int(Double(max(record.durationSeconds, 1)) * playbackProgress)))
                        Spacer()
                        Text(NativeTimeFormatter.timerString(seconds: max(record.durationSeconds, 1)))
                    }
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                }
            }

            if let summary = record.aiSummary {
                VStack(alignment: .leading, spacing: 6) {
                    Label("端侧 AI 通话摘要", systemImage: "sparkles")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.indigo)
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.indigo.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            if !record.transcript.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("完整语音转写")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Button("复制全文") {
                            let full = record.transcript.map { "[\($0.timestamp)] \($0.speaker): \($0.text)" }.joined(separator: "\n")
                            UIPasteboard.general.string = full
                            Haptics.success()
                            store.showToast("已复制通话转写文稿", symbol: "doc.on.doc.fill")
                        }
                        .font(.caption.weight(.medium))
                    }

                    ForEach(record.transcript) { line in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(line.speaker)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(line.isRemote ? .blue : .green)
                                Text(line.timestamp)
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.tertiary)
                            }
                            Text(line.text)
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func quickActionButton(title: String, symbol: String, tint: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(tint ?? .primary)
                    .frame(width: 56, height: 56)
                    .glassEffect(
                        .regular.tint(tint?.opacity(0.25)).interactive(),
                        in: .circle
                    )
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.primary)
            }
        }
        .buttonStyle(.plain)
    }

    private func togglePlayback() {
        Haptics.light()
        if isPlayingAudio {
            isPlayingAudio = false
            playbackTask?.cancel()
        } else {
            if playbackProgress >= 0.99 { playbackProgress = 0 }
            isPlayingAudio = true
            playbackTask = Task {
                while !Task.isCancelled && isPlayingAudio {
                    try? await Task.sleep(for: .milliseconds(120))
                    guard !Task.isCancelled else { break }
                    let step = (0.12 * playbackRate) / Double(max(record.durationSeconds, 10))
                    playbackProgress = min(1.0, playbackProgress + step)
                    if playbackProgress >= 1.0 {
                        isPlayingAudio = false
                        break
                    }
                }
            }
        }
    }

    private func cycleRate() {
        Haptics.light()
        if playbackRate == 1.0 {
            playbackRate = 1.5
        } else if playbackRate == 1.5 {
            playbackRate = 2.0
        } else {
            playbackRate = 1.0
        }
    }

    private var directionLabel: String {
        switch record.direction {
        case .incoming: return "呼入电话"
        case .outgoing: return "呼出电话"
        case .missed: return "未接来电"
        }
    }

    private var directionSymbol: String {
        switch record.direction {
        case .incoming: return "phone.arrow.down.left.fill"
        case .outgoing: return "phone.arrow.up.right.fill"
        case .missed: return "phone.arrow.down.left.fill"
        }
    }
}
