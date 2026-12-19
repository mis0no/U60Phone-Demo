import SwiftUI
import UIKit

struct CallDetailView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let record: CallRecord

    @State private var audioPlayer = CallAudioPlayerController()
    @State private var isPlayingDemo = false
    @State private var demoProgress: Double = 0.0
    @State private var playbackRate: Double = 1.0
    @State private var demoPlaybackTask: Task<Void, Never>?

    private var liveRecord: CallRecord {
        store.callRecords.first(where: { $0.id == record.id }) ?? record
    }

    private var realRecordingURL: URL? {
        guard let fileName = liveRecord.recordingFileName else { return nil }
        let url = CallAudioRecorderService.fileURL(for: fileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private var isPlayingAudio: Bool {
        realRecordingURL != nil ? audioPlayer.isPlaying : isPlayingDemo
    }

    private var playbackProgress: Double {
        realRecordingURL != nil ? audioPlayer.progress : demoProgress
    }

    private var displayedElapsedSeconds: Int {
        if realRecordingURL != nil {
            return audioPlayer.currentSeconds
        }
        return Int(Double(max(record.durationSeconds, 1)) * demoProgress)
    }

    private var displayedTotalSeconds: Int {
        if realRecordingURL != nil && audioPlayer.totalSeconds > 0 {
            return audioPlayer.totalSeconds
        }
        return max(record.durationSeconds, 1)
    }

    private var matchedContact: PhoneContact? {
        store.contact(matching: record.phoneNumber)
    }

    private var translucentCardColor: Color {
        Color.white.opacity(colorScheme == .dark ? 0.10 : 0.15)
    }

    var body: some View {
        let usesDarkStatusBar = (colorScheme == .light && matchedContact?.avatarImageData == nil)

        GeometryReader { geo in
            let totalW = geo.size.width + geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing
            let totalH = geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom
            let windowBounds: CGRect? = {
                let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
                return (scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first)?.bounds
            }()
            let isLandscapeWindow = windowBounds.map { $0.width > $0.height } ?? false
            let isDuoLandscapeDetail = (horizontalSizeClass == .regular && isLandscapeWindow)
            let isDuoPortraitDetail = (horizontalSizeClass == .regular && !isLandscapeWindow)
            // 点对点复刻 Apple iPhone Duo 官方截图：
            // - 展开横屏右栏 (1024×720)：头像直径 27.9%H (186pt)，头像顶距 17.1%H (114pt)，卡片宽 39.1%W
            // - 展开竖屏全屏 (720×1024)：头像直径 29.0%H (276pt)，头像顶距 12.0%H (114pt)，卡片宽 70.0%W (468pt)
            let heroSize: CGFloat = isDuoLandscapeDetail
                ? min(210, max(160, floor(totalH * 0.279)))
                : (isDuoPortraitDetail
                    ? min(296, max(230, min(totalW * 0.44, floor(totalH * 0.290))))
                    : min(225, max(140, min(geo.size.width * 0.56, totalH * 0.26))))
            let heroTopPad: CGFloat = isDuoLandscapeDetail
                ? max(16, floor(totalH * 0.171) - geo.safeAreaInsets.top)
                : (isDuoPortraitDetail
                    ? max(16, floor(totalH * 0.120) - geo.safeAreaInsets.top)
                    : (geo.safeAreaInsets.top < 30 ? 32 : 8))
            let cardMaxWidth: CGFloat = isDuoPortraitDetail ? max(400, floor(totalW * 0.70)) : 520
            let cardHorizontalPadding: CGFloat = isDuoLandscapeDetail ? 12 : 16

            ZStack {
                // 同步日/夜 3×3 MeshGradient 全屏海报，让头像与 4 颗按钮保持自然光学折射
                PosterMeshBackgroundView(imageData: matchedContact?.avatarImageData)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 22) {
                        VStack(spacing: 12) {
                            callDetailHeroAvatar(size: heroSize)

                            Text(record.displayName)
                                .font(.system(size: heroSize < 190 ? 28 : 32, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.top, 4)

                            Text("\(record.phoneNumber) · \(record.region)")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.82))

                            // 4 颗统一原生高透光 .glassEffect(.clear.interactive(), in: .circle) 按钮
                            HStack(spacing: 14) {
                                quickActionButton(title: "信息", symbol: "message.fill") {
                                    store.openMessageFlow(phoneNumber: record.phoneNumber, displayName: record.displayName)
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
                            .padding(.top, 6)
                        }
                        .padding(.top, heroTopPad)

                        // 通话元数据卡片（半透明融入海报，按展开竖屏 70%W / 横屏 39%W 居中）
                        VStack(alignment: .leading, spacing: 12) {
                            Text(NativeTimeFormatter.detailDateTime(for: record.date))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.78))

                            HStack {
                                Label(directionLabel, systemImage: directionSymbol)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(record.direction == .missed ? Color(red: 1.0, green: 0.45, blue: 0.42) : .white)
                                Spacer()
                                Text(record.formattedDuration)
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.80))
                            }

                            Rectangle()
                                .fill(.white.opacity(0.16))
                                .frame(height: 0.5)

                            HStack {
                                Text("呼叫线路")
                                    .font(.body)
                                    .foregroundStyle(.white.opacity(0.78))
                                Spacer()
                                Text("中国联通 VoLTE · 家中 U60 Pro")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.white)
                            }
                        }
                        .padding(18)
                        .background(translucentCardColor, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .frame(maxWidth: cardMaxWidth)
                        .padding(.horizontal, cardHorizontalPadding)

                        // 录音播放器 + AI 摘要 + 逐句转写
                        if record.hasRecording {
                            recordingCard
                                .frame(maxWidth: cardMaxWidth)
                                .padding(.horizontal, cardHorizontalPadding)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 36)
                }
                .scrollEdgeEffectStyle(.soft, for: .top)
            }
        }
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .toolbarColorScheme(usesDarkStatusBar ? .light : .dark, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            demoPlaybackTask?.cancel()
            isPlayingDemo = false
            audioPlayer.stop()
        }
    }

    @ViewBuilder
    private func callDetailHeroAvatar(size: CGFloat) -> some View {
        if let matchedContact, let data = matchedContact.avatarImageData, let uiImage = PosterPaletteExtractor.cachedImage(for: data) {
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * (50.0 / 225.0), style: .continuous))
        } else if let matchedContact {
            CrystalLensAvatarCircle(size: size) {
                Text(matchedContact.resolvedMonogram)
                    .font(.system(size: size * (92.0 / 225.0), weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.95))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .padding(.horizontal, 16)
            }
        } else {
            // 陌生来电：100% 零雾度晶莹透明镜片自适应大头像 + 白色人物剪影
            CrystalLensAvatarCircle(size: size) {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .scaledToFit()
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .clear)
                    .frame(width: size * (214.0 / 225.0), height: size * (214.0 / 225.0))
            }
        }
    }

    private var recordingCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("通话录音与端侧转写", systemImage: "waveform.mid")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    cycleRate()
                } label: {
                    Text("\(playbackRate == 1.0 ? "1x" : String(format: "%.1fx", playbackRate))")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                }
                .buttonStyle(.plain)
                .glassEffect(.clear.interactive(), in: .capsule)
            }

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
                .glassEffect(.clear.interactive(), in: .circle)

                VStack(alignment: .leading, spacing: 6) {
                    LiveAudioWaveformView(isActive: isPlayingAudio, tint: .white, barCount: 22)
                    ProgressView(value: playbackProgress)
                        .tint(.white)
                    HStack {
                        Text(NativeTimeFormatter.timerString(seconds: displayedElapsedSeconds))
                        Spacer()
                        Text(NativeTimeFormatter.timerString(seconds: displayedTotalSeconds))
                    }
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.74))
                }
            }

            if let summary = liveRecord.aiSummary {
                VStack(alignment: .leading, spacing: 6) {
                    Label("端侧 AI 通话摘要", systemImage: "sparkles")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.95))
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            if !liveRecord.transcript.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("完整语音转写")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                        Spacer()
                        Button("复制全文") {
                            let full = liveRecord.transcript.map { "[\($0.timestamp)] \($0.speaker): \($0.text)" }.joined(separator: "\n")
                            UIPasteboard.general.string = full
                            Haptics.success()
                            store.showToast("已复制通话转写文稿", symbol: "doc.on.doc.fill")
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white.opacity(0.9))
                    }

                    ForEach(liveRecord.transcript) { line in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(line.speaker)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(line.isRemote ? Color.cyan : Color.green)
                                Text(line.timestamp)
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.62))
                            }
                            Text(line.text)
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.94))
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .padding(18)
        .background(translucentCardColor, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func quickActionButton(title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 58, height: 58)
                    .glassEffect(.clear.interactive(), in: .circle)
                Text(title)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.92))
            }
        }
        .buttonStyle(.plain)
    }

    private func togglePlayback() {
        Haptics.light()
        if let url = realRecordingURL {
            if !audioPlayer.loadAndToggle(url: url) {
                store.showToast("录音文件回放失败", symbol: "exclamationmark.triangle")
            }
            return
        }

        if isPlayingDemo {
            isPlayingDemo = false
            demoPlaybackTask?.cancel()
        } else {
            if demoProgress >= 0.99 { demoProgress = 0 }
            isPlayingDemo = true
            demoPlaybackTask = Task {
                while !Task.isCancelled && isPlayingDemo {
                    try? await Task.sleep(for: .milliseconds(120))
                    guard !Task.isCancelled else { break }
                    let step = (0.12 * playbackRate) / Double(max(record.durationSeconds, 10))
                    demoProgress = min(1.0, demoProgress + step)
                    if demoProgress >= 1.0 {
                        isPlayingDemo = false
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
        audioPlayer.setRate(playbackRate)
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
