import SwiftUI
import UIKit

/// 统一通话页面（严格按 Section 4, 5, 7 规范实现）：
/// - 拨号后直接进入，无“等待网关确认”中转页
/// - 号码/联系人 30–36pt、独立号码行、归属地 18–22pt、计时 20–24pt（仅真实接通后才计时）
/// - 正常时不常驻“音频连接中”等技术状态，异常时提供恢复入口
/// - 支持通话中 DTMF 键盘、手动开启带对方同意提醒的本地录音、关闭面板后仍持续显示字幕的同声传译、通话质量详情
struct ActiveCallOverlay: View {
    @Environment(VoxoraStore.self) private var store
    let call: ActiveCallState

    @State private var showRecordingConsentAlert = false
    @State private var showInterpretationSheet = false
    @State private var showQualitySheet = false

    private let dtmfRows: [[(String, String)]] = [
        [("1", ""), ("2", "ABC"), ("3", "DEF")],
        [("4", "GHI"), ("5", "JKL"), ("6", "MNO")],
        [("7", "PQRS"), ("8", "TUV"), ("9", "WXYZ")],
        [("*", ""), ("0", "+"), ("#", "")]
    ]

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.08, green: 0.13, blue: 0.24),
                    Color(red: 0.05, green: 0.07, blue: 0.13)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                // 顶部线路胶囊 + 通话质量详情按钮 + 真实录音状态
                HStack(spacing: 8) {
                    Button {
                        showQualitySheet = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "antenna.radiowaves.left.and.right")
                                .font(.caption)
                                .foregroundStyle(.cyan)
                            Text("\(call.simLabel) · \(call.gatewayName)")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .capsule)

                    Spacer()

                    if call.isRecording, let recStart = call.recordingStartedAt {
                        TimelineView(.periodic(from: recStart, by: 1.0)) { ctx in
                            let sec = max(0, Int(ctx.date.timeIntervalSince(recStart)))
                            Button {
                                store.stopManualCallRecording()
                            } label: {
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(.red)
                                        .frame(width: 8, height: 8)
                                    Text("录音 \(TimeFormatHelper.timerString(seconds: sec))")
                                        .font(.caption.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(.white)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                            }
                            .buttonStyle(.plain)
                            .glassEffect(.regular.tint(.red.opacity(0.45)).interactive(), in: .capsule)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)

                // 核心身份信息区（严格遵循字号与独立分行要求：名称/号码 34pt、归属地 20pt、接通后计时 22pt）
                VStack(spacing: 6) {
                    if let connectedAt = call.phase.connectedDate {
                        TimelineView(.periodic(from: connectedAt, by: 1.0)) { ctx in
                            let elapsed = max(0, Int(ctx.date.timeIntervalSince(connectedAt)))
                            Text(TimeFormatHelper.timerString(seconds: elapsed))
                                .font(.system(size: 22, weight: .medium).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.88))
                        }
                    } else {
                        Text(call.phase.statusDisplayText)
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(.white.opacity(0.82))
                    }

                    Text(call.contactName ?? call.phoneNumber)
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .padding(.top, 2)

                    // 通讯录命中联系人时，保留号码作为独立信息行
                    if call.contactName != nil {
                        Text(call.phoneNumber)
                            .font(.system(size: 18, weight: .regular).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.76))
                    }

                    // 归属地单独分行展示（18–22pt）
                    Text(call.region)
                        .font(.system(size: 20, weight: .regular))
                        .foregroundStyle(.white.opacity(0.72))
                }
                .padding(.top, 22)
                .padding(.horizontal, 24)

                // 仅异常时显示提示与恢复入口（正常情况不常驻技术状态）
                if let anomaly = call.quality.anomalyMessage ?? call.recordingErrorNote {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.yellow)
                        Text(anomaly)
                            .font(.caption)
                            .foregroundStyle(.white)
                        Spacer()
                        Button("恢复音频") {
                            CallKitBridge.shared.configureVoiceAudioSession(speakerOn: call.isSpeakerOn)
                            store.activeCall?.quality.anomalyMessage = nil
                            store.activeCall?.recordingErrorNote = nil
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.cyan)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.yellow.opacity(0.18), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                }

                // 中间区域：DTMF 键盘 或 持续显示的同声传译双语字幕
                Spacer(minLength: 14)

                if call.showDTMFKeypad {
                    inCallDTMFView
                } else if store.interpretationService.isEnabled {
                    persistentSubtitlesCard
                }

                Spacer(minLength: 14)

                // 底部操作区：来电未接听 vs 通话控制矩阵
                if call.isIncoming && !call.phase.isConnected {
                    incomingActionBar
                } else {
                    if !call.showDTMFKeypad {
                        callControlMatrix
                    }
                    bottomHangupRow
                }
            }
        }
        .preferredColorScheme(.dark)
        .alert("开始通话录音前请告知对方", isPresented: $showRecordingConsentAlert) {
            Button("已告知对方并开始录音") {
                store.startManualCallRecording()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("开启本地双声道通话录音前，请遵守当地法规先向对方明确告知并取得同意。录音仅保存在本机，不会上传至云端。")
        }
        .sheet(isPresented: $showInterpretationSheet) {
            InterpretationPanelSheet()
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showQualitySheet) {
            CallQualityInspectorSheet(call: call)
                .presentationDetents([.medium, .large])
        }
    }

    // MARK: - Subviews

    private var persistentSubtitlesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("同声传译进行中（\(store.interpretationService.myLanguage.displayName) ⇄ \(store.interpretationService.remoteLanguage.displayName)）", systemImage: "translate")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.cyan)
                Spacer()
                Button("面板") {
                    showInterpretationSheet = true
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                Button("停用") {
                    store.interpretationService.stopInterpretation()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.red)
            }

            if let warn = store.interpretationService.capabilityWarning {
                Text(warn)
                    .font(.caption2)
                    .foregroundStyle(.yellow)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if store.interpretationService.entries.isEmpty {
                        Text("正在监听双向语流，也可点右上角「面板」输入文字翻译并播报…")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.68))
                    } else {
                        ForEach(store.interpretationService.entries) { entry in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(entry.isLocalSpeaker ? "我方（\(entry.sourceLanguage.displayName)）" : "对方（\(entry.sourceLanguage.displayName)）")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(entry.isLocalSpeaker ? .green : .cyan)
                                    Spacer()
                                    Button {
                                        store.interpretationService.manualPlay(entry: entry)
                                    } label: {
                                        Image(systemName: "speaker.wave.2.fill")
                                            .font(.caption)
                                            .foregroundStyle(.white.opacity(0.85))
                                    }
                                    Button {
                                        UIPasteboard.general.string = entry.translatedText
                                        store.showToast("已复制译文")
                                    } label: {
                                        Image(systemName: "doc.on.doc")
                                            .font(.caption)
                                            .foregroundStyle(.white.opacity(0.85))
                                    }
                                }
                                Text(entry.originalText)
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.70))
                                Text(entry.translatedText)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.white)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                }
            }
            .frame(maxHeight: 200)
        }
        .padding(14)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, 18)
    }

    private var inCallDTMFView: some View {
        VStack(spacing: 12) {
            VStack(spacing: 4) {
                Text(call.dtmfSequence.isEmpty ? "已输入按键将按序发往当前网关" : call.dtmfSequence)
                    .font(.title3.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)

                if let last = call.dtmfHistory.last {
                    Text(last.deliveredToGateway ? "已提交按键「\(last.digit)」至网关（本机提示音≠运营商确认）" : (last.errorNote ?? "发送失败"))
                        .font(.caption2)
                        .foregroundStyle(last.deliveredToGateway ? .white.opacity(0.65) : .red)
                }
            }
            .padding(.horizontal, 24)

            VStack(spacing: 12) {
                ForEach(dtmfRows.indices, id: \.self) { r in
                    HStack(spacing: 22) {
                        ForEach(dtmfRows[r], id: \.0) { digit, letters in
                            Button {
                                store.sendDTMF(digit)
                            } label: {
                                VStack(spacing: 0) {
                                    Text(digit)
                                        .font(.system(size: 30, weight: .regular))
                                        .foregroundStyle(.white)
                                    if !letters.isEmpty {
                                        Text(letters)
                                            .font(.system(size: 9, weight: .bold))
                                            .foregroundStyle(.white.opacity(0.7))
                                    }
                                }
                                .frame(width: 72, height: 72)
                            }
                            .buttonStyle(.plain)
                            .glassEffect(.regular.interactive(), in: .circle)
                        }
                    }
                }
            }
        }
    }

    private var callControlMatrix: some View {
        GlassEffectContainer(spacing: 24) {
            VStack(spacing: 18) {
                HStack(spacing: 24) {
                    controlTile(
                        title: "扬声器",
                        symbol: "speaker.wave.3.fill",
                        isActive: call.isSpeakerOn
                    ) {
                        store.toggleSpeaker()
                    }

                    controlTile(
                        title: "静音",
                        symbol: call.isMuted ? "mic.slash.fill" : "mic.fill",
                        isActive: call.isMuted
                    ) {
                        store.toggleMute()
                    }

                    controlTile(
                        title: "拨号键盘",
                        symbol: "circle.grid.3x3.fill",
                        isActive: call.showDTMFKeypad
                    ) {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            store.activeCall?.showDTMFKeypad = true
                        }
                    }
                }

                HStack(spacing: 24) {
                    controlTile(
                        title: call.isRecording ? "停止录音" : "录音",
                        symbol: call.isRecording ? "stop.circle.fill" : "record.circle",
                        isActive: call.isRecording,
                        activeTint: .red,
                        disabled: !call.phase.isConnected
                    ) {
                        if call.isRecording {
                            store.stopManualCallRecording()
                        } else {
                            showRecordingConsentAlert = true
                        }
                    }

                    controlTile(
                        title: "同声传译",
                        symbol: "translate",
                        isActive: store.interpretationService.isEnabled,
                        activeTint: .cyan,
                        disabled: !call.phase.isConnected
                    ) {
                        if !store.interpretationService.isEnabled {
                            store.interpretationService.startInterpretation(
                                inEvaluationMode: store.currentAccount?.isEvaluationSandbox ?? true
                            )
                        }
                        showInterpretationSheet = true
                    }

                    controlTile(
                        title: "通话质量",
                        symbol: "waveform.path.ecg",
                        isActive: false
                    ) {
                        showQualitySheet = true
                    }
                }
            }
        }
        .padding(.bottom, 26)
    }

    private var bottomHangupRow: some View {
        HStack(spacing: 34) {
            if call.showDTMFKeypad {
                Color.clear.frame(width: 66, height: 1)
            }

            Button {
                store.endActiveCall(reason: "已挂断")
            } label: {
                Image(systemName: "phone.down.fill")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 76, height: 76)
                    .glassEffect(.regular.tint(.red).interactive(), in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("挂断")

            if call.showDTMFKeypad {
                Button("隐藏") {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        store.activeCall?.showDTMFKeypad = false
                    }
                }
                .font(.body.weight(.medium))
                .foregroundStyle(.white)
                .frame(width: 66)
            }
        }
        .padding(.bottom, 38)
    }

    private var incomingActionBar: some View {
        HStack(spacing: 76) {
            Button {
                store.endActiveCall(reason: "已拒接")
            } label: {
                VStack(spacing: 8) {
                    Image(systemName: "phone.down.fill")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 76, height: 76)
                        .glassEffect(.regular.tint(.red).interactive(), in: .circle)
                    Text("拒接")
                        .font(.subheadline)
                        .foregroundStyle(.white)
                }
            }
            .buttonStyle(.plain)

            Button {
                store.answerIncomingCall()
            } label: {
                VStack(spacing: 8) {
                    Image(systemName: "phone.fill")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 76, height: 76)
                        .glassEffect(.regular.tint(.green).interactive(), in: .circle)
                    Text("接听")
                        .font(.subheadline)
                        .foregroundStyle(.white)
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.bottom, 48)
    }

    private func controlTile(
        title: String,
        symbol: String,
        isActive: Bool,
        activeTint: Color = .white,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(isActive && activeTint == .white ? Color.black : Color.white)
                    .frame(width: 70, height: 70)
                    .background(isActive && activeTint == .white ? Color.white : Color.clear, in: Circle())
                    .glassEffect(
                        isActive && activeTint != .white
                            ? .regular.tint(activeTint).interactive()
                            : .regular.interactive(),
                        in: .circle
                    )
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(disabled ? 0.45 : 0.9))
            }
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.5 : 1.0)
    }
}

/// 同声传译设置与文字输入翻译面板（关闭此面板绝不关闭同传！）
private struct InterpretationPanelSheet: View {
    @Environment(VoxoraStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var typedText: String = ""

    var body: some View {
        @Bindable var interp = store.interpretationService
        NavigationStack {
            Form {
                Section("语言方向与播报控制") {
                    Picker("我的语言", selection: $interp.myLanguage) {
                        ForEach(InterpretationLanguage.allCases) { lang in
                            Text(lang.displayName).tag(lang)
                        }
                    }
                    Picker("对方语言", selection: $interp.remoteLanguage) {
                        ForEach(InterpretationLanguage.allCases) { lang in
                            Text(lang.displayName).tag(lang)
                        }
                    }
                    Button {
                        interp.swapLanguages()
                    } label: {
                        Label("一键互换双方语言", systemImage: "arrow.left.arrow.right")
                    }

                    Toggle("自动播放译文语音（方向隔离防回环）", isOn: $interp.autoPlayEnabled)
                }

                Section("输入文字并翻译播放 / 发送给对方") {
                    TextField("输入想对对方说的内容…", text: $typedText)
                    HStack {
                        Button("仅翻译显示") {
                            interp.submitTypedText(typedText, playOrInjectImmediately: false)
                            typedText = ""
                        }
                        .disabled(typedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        Spacer()

                        Button("翻译并播报发送") {
                            interp.submitTypedText(typedText, playOrInjectImmediately: true)
                            typedText = ""
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(typedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                Section {
                    Button(role: .destructive) {
                        interp.stopInterpretation()
                        dismiss()
                    } label: {
                        Label("停用同声传译", systemImage: "stop.circle")
                            .frame(maxWidth: .infinity)
                    }
                } footer: {
                    Text("提示：直接点击右上角「收起面板」不会停止同声传译，通话主页面将继续实时显示双方原文与译文，直至您主动点击「停用」。")
                }
            }
            .navigationTitle("同声传译")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("收起面板") { dismiss() }
                }
            }
        }
    }
}

/// 通话质量与媒体安全诊断面板（Section 5.1 & 7）
private struct CallQualityInspectorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let call: ActiveCallState

    var body: some View {
        NavigationStack {
            List {
                Section("实时语音媒体指标") {
                    LabeledContent("音频封装", value: call.quality.codecFormat)
                    LabeledContent("首音时间", value: "\(call.quality.firstAudioMs) ms")
                    LabeledContent("往返延迟 (RTT)", value: "\(call.quality.rttMs) ms")
                    LabeledContent("网络抖动 (Jitter)", value: "\(call.quality.jitterMs) ms")
                    LabeledContent("上行发送帧数", value: "\(call.quality.txFrames)")
                    LabeledContent("下行接收帧数", value: "\(call.quality.rxFrames)")
                    LabeledContent("缓冲丢弃帧数", value: "\(call.quality.droppedFrames)")
                    LabeledContent("采集 / 输出状态", value: "\(call.quality.captureStatus) · \(call.quality.outputStatus)")
                }

                Section("强绑定身份与加密边界") {
                    LabeledContent("通话 ID", value: String(call.identity.callID.uuidString.prefix(8)))
                    LabeledContent("通话代次", value: "Gen #\(call.identity.generation)")
                    LabeledContent("网关 / 线路", value: "\(call.gatewayName) · \(call.simLabel)")
                    VStack(alignment: .leading, spacing: 4) {
                        Text("媒体密钥与加密校验")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(call.quality.mediaEncryptionNote)
                            .font(.footnote)
                    }
                }
            }
            .navigationTitle("通话质量详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}
