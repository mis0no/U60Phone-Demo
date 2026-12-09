import SwiftUI

struct ActiveCallView: View {
    @Environment(AppStore.self) private var store
    let session: CallSession

    private let inCallKeys: [[(String, String)]] = [
        [("1", ""), ("2", "ABC"), ("3", "DEF")],
        [("4", "GHI"), ("5", "JKL"), ("6", "MNO")],
        [("7", "PQRS"), ("8", "TUV"), ("9", "WXYZ")],
        [("*", ""), ("0", "+"), ("#", "")]
    ]

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.09, green: 0.14, blue: 0.21),
                    Color(red: 0.05, green: 0.07, blue: 0.11),
                    Color.black
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            Circle()
                .fill(session.avatarHue.gradientColors.first?.opacity(0.28) ?? Color.green.opacity(0.25))
                .frame(width: 320, height: 320)
                .blur(radius: 90)
                .offset(y: -210)

            VStack(spacing: 0) {
                // 顶部左：录音状态液态玻璃按钮；右：香港阿里云中继延迟
                HStack {
                    Button {
                        Haptics.light()
                        store.activeCall?.isRecording.toggle()
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(session.isRecording ? Color.red : Color.gray)
                                .frame(width: 8, height: 8)
                            Text(session.isRecording ? "录音中" : "已暂停录音")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(
                        session.isRecording ? .regular.tint(.red.opacity(0.4)).interactive() : .regular.interactive(),
                        in: .capsule
                    )

                    Spacer()

                    HStack(spacing: 5) {
                        Image(systemName: "waveform")
                            .font(.caption2)
                            .foregroundStyle(.green)
                        Text("香港阿里云 · \(store.gateway.relayLatencyMs)ms")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .glassEffect(.regular, in: .capsule)
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)

                // 顶部居中通话人 + 实时计时器
                VStack(spacing: 6) {
                    if let connectedAt = session.connectedAt {
                        TimelineView(.periodic(from: connectedAt, by: 1.0)) { context in
                            let elapsed = max(0, Int(context.date.timeIntervalSince(connectedAt)))
                            Text(NativeTimeFormatter.timerString(seconds: elapsed))
                                .font(.title3.monospacedDigit().weight(.medium))
                                .foregroundStyle(.white.opacity(0.82))
                        }
                    } else {
                        Text("正在通过家中联通 VoLTE 呼叫…")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white.opacity(0.75))
                    }

                    Text(session.showInCallKeypad && !session.dtmfEntered.isEmpty ? session.dtmfEntered : session.displayName)
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)

                    if !session.showInCallKeypad {
                        Text("\(session.region) · 中国联通")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.68))
                    }
                }
                .padding(.top, 24)
                .padding(.horizontal, 24)

                // 中间区域：实时字幕 / 通话中拨号键盘 / 动态波形
                Spacer(minLength: 16)

                if session.showInCallKeypad {
                    inCallKeypadGrid
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                } else if session.showLiveCaptions {
                    liveCaptionsPanel
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                } else {
                    VStack(spacing: 16) {
                        ContactAvatarView(
                            initials: session.avatarInitials,
                            symbol: session.avatarSymbol,
                            style: session.avatarHue,
                            size: 96
                        )
                        LiveAudioWaveformView(
                            isActive: session.isAnswered && !session.isMuted,
                            tint: .white,
                            barCount: 20
                        )
                    }
                }

                Spacer(minLength: 20)

                // 底部 2x3 圆形液态玻璃控制矩阵 + 挂断键
                VStack(spacing: 28) {
                    if !session.showInCallKeypad {
                        GlassEffectContainer(spacing: 26) {
                            VStack(spacing: 20) {
                                HStack(spacing: 26) {
                                    callControlTile(
                                        title: "扬声器",
                                        symbol: "speaker.wave.3.fill",
                                        isSelected: session.isSpeakerOn
                                    ) {
                                        Haptics.light()
                                        store.activeCall?.isSpeakerOn.toggle()
                                    }

                                    callControlTile(
                                        title: "静音",
                                        symbol: session.isMuted ? "mic.slash.fill" : "mic.fill",
                                        isSelected: session.isMuted
                                    ) {
                                        Haptics.light()
                                        store.activeCall?.isMuted.toggle()
                                    }

                                    callControlTile(
                                        title: "拨号键盘",
                                        symbol: "circle.grid.3x3.fill",
                                        isSelected: session.showInCallKeypad
                                    ) {
                                        Haptics.light()
                                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                            store.activeCall?.showInCallKeypad = true
                                        }
                                    }
                                }

                                HStack(spacing: 26) {
                                    callControlTile(
                                        title: "录音",
                                        symbol: "record.circle",
                                        isSelected: session.isRecording,
                                        activeTint: .red
                                    ) {
                                        Haptics.light()
                                        store.activeCall?.isRecording.toggle()
                                    }

                                    callControlTile(
                                        title: "实时转写",
                                        symbol: "captions.bubble.fill",
                                        isSelected: session.showLiveCaptions,
                                        activeTint: .indigo
                                    ) {
                                        Haptics.light()
                                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                            store.activeCall?.showLiveCaptions.toggle()
                                        }
                                    }

                                    callControlTile(
                                        title: "AI 答录",
                                        symbol: "sparkles",
                                        isSelected: false
                                    ) {
                                        Haptics.light()
                                        store.showToast("AI 自动答录将在正式版中接入端侧模型", symbol: "sparkles")
                                    }
                                }
                            }
                        }
                    }

                    // 挂断键 & 隐藏拨号盘
                    HStack(spacing: 36) {
                        if session.showInCallKeypad {
                            Spacer()
                                .frame(width: 64)
                        }

                        Button {
                            store.declineOrEndCall()
                        } label: {
                            Image(systemName: "phone.down.fill")
                                .font(.system(size: 30, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 76, height: 76)
                                .glassEffect(.regular.tint(.red).interactive(), in: .circle)
                        }
                        .buttonStyle(.plain)

                        if session.showInCallKeypad {
                            Button("隐藏") {
                                Haptics.light()
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                    store.activeCall?.showInCallKeypad = false
                                }
                            }
                            .font(.body.weight(.medium))
                            .foregroundStyle(.white)
                            .frame(width: 64)
                        }
                    }
                }
                .padding(.bottom, 44)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func callControlTile(
        title: String,
        symbol: String,
        isSelected: Bool,
        activeTint: Color = .white,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(isSelected && activeTint == .white ? Color.black : Color.white)
                    .frame(width: 72, height: 72)
                    .background(
                        isSelected && activeTint == .white ? Color.white : Color.clear,
                        in: Circle()
                    )
                    .glassEffect(
                        isSelected && activeTint != .white
                            ? .regular.tint(activeTint).interactive()
                            : .regular.interactive(),
                        in: .circle
                    )

                Text(title)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.88))
            }
        }
        .buttonStyle(.plain)
    }

    private var liveCaptionsPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("端侧实时语音转写", systemImage: "captions.bubble.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
                Spacer()
                Text("Opus 8kHz")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.55))
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if session.liveCaptionLines.isEmpty {
                        Text("正在监听通话语音流…")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.6))
                    } else {
                        ForEach(session.liveCaptionLines) { line in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(line.speaker)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(line.isRemote ? .cyan : .green)
                                Text(line.text)
                                    .font(.subheadline)
                                    .foregroundStyle(.white)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
            .frame(maxHeight: 160)
        }
        .padding(16)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(.horizontal, 22)
    }

    private var inCallKeypadGrid: some View {
        GlassEffectContainer(spacing: 18) {
            VStack(spacing: 14) {
                ForEach(inCallKeys.indices, id: \.self) { row in
                    HStack(spacing: 22) {
                        ForEach(inCallKeys[row], id: \.0) { digit, letters in
                            Button {
                                Haptics.light()
                                DTMFTonePlayer.play(for: digit)
                                store.activeCall?.dtmfEntered.append(digit)
                            } label: {
                                VStack(spacing: 0) {
                                    if digit == "*" {
                                        SixSpokeAsteriskShape()
                                            .stroke(Color.white, style: StrokeStyle(lineWidth: 2.0, lineCap: .round))
                                            .frame(width: 17, height: 17)
                                    } else {
                                        Text(digit)
                                            .font(.system(size: digit == "#" ? 28 : 30, weight: .regular))
                                            .foregroundStyle(.white)
                                    }
                                    if !letters.isEmpty {
                                        Text(letters)
                                            .font(.system(size: 9, weight: .semibold))
                                            .tracking(1.4)
                                            .foregroundStyle(.white.opacity(0.75))
                                    }
                                }
                                .frame(width: 72, height: 72)
                                .glassEffect(.regular.interactive(), in: .circle)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }
}
