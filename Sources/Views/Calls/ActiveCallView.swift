import SwiftUI
import UIKit

struct ActiveCallView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let session: CallSession

    @State private var showingCallerSheet = false

    private let inCallKeys: [[(String, String)]] = [
        [("1", ""), ("2", "ABC"), ("3", "DEF")],
        [("4", "GHI"), ("5", "JKL"), ("6", "MNO")],
        [("7", "PQRS"), ("8", "TUV"), ("9", "WXYZ")],
        [("*", ""), ("0", "+"), ("#", "")]
    ]

    private var matchedContact: PhoneContact? {
        store.contact(matching: session.phoneNumber)
    }

    /// 方案 A：正常网络（<180ms 且 IMS 已注册）顶栏 100% 留白；仅高延迟或异常时浮现提示
    private var networkWarningText: String? {
        if !store.gateway.imsRegistered {
            return "网关重连中"
        }
        if store.gateway.relayLatencyMs >= 180 {
            return "网络波动 · \(store.gateway.relayLatencyMs)ms"
        }
        return nil
    }

    var body: some View {
        GeometryReader { geo in
            let isLandscapeSplit = (horizontalSizeClass == .regular && geo.size.width > geo.size.height)
            let isPortraitRegular = (horizontalSizeClass == .regular && geo.size.height >= geo.size.width)

            ZStack {
                // 严格保留 2 种日/夜自适应原生背景逻辑：有联系人照片 -> 全屏照片实时高斯模糊；其余 -> 日/夜自适应 3×3 MeshGradient 海报
                PosterMeshBackgroundView(
                    imageData: matchedContact?.avatarImageData,
                    blurPhotoForCallScreen: true
                )

                if isLandscapeSplit {
                    landscapeDuoCallLayout(geo: geo)
                } else {
                    verticalCallLayout(geo: geo, showHeroAvatar: isPortraitRegular)
                }
            }
        }
        // 严格使用系统原生底部 .sheet 拉起联系人名片页（支持已知 & 未知联系人双态）
        .sheet(isPresented: $showingCallerSheet) {
            InCallCallerCardSheet(
                phoneNumber: session.phoneNumber,
                displayName: session.displayName,
                region: session.region,
                matchedContact: matchedContact
            )
        }
    }

    /// iPhone Duo 展开横屏通话布局（严格复刻 Apple 官方参考图：左 50% 超大居中头像 + 右 50% 状态/姓名/归属地与 2×3 液态玻璃控制钮，严格跟随日夜切换）
    private func landscapeDuoCallLayout(geo: GeometryProxy) -> some View {
        let fullW = geo.size.width + geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing
        let leftHalfW = max(260, floor(fullW * 0.5) - geo.safeAreaInsets.leading)
        let rightUsableW = max(250, geo.size.width - leftHalfW)
        let heroDiameter = session.showLiveCaptions
            ? min(200, max(140, geo.size.height * 0.30))
            : min(365, max(210, min(leftHalfW * 0.74, geo.size.height * 0.54)))
        let tileSize = min(78, max(60, floor((rightUsableW - 84) / 3)))
        let colGap = min(30, max(16, (rightUsableW - tileSize * 3) / 4))
        let inCallKeySize = min(62, max(48, floor((geo.size.height - 220) / 5.4)))
        let inCallKeyGap = min(20, max(12, inCallKeySize * 0.28))

        return HStack(spacing: 0) {
            // 左 50%：严格沿用已确认的统一联系人头像显示规则（照片圆角方图 / 已知无图零雾度液态玻璃首字 / 陌生来电零雾度液态玻璃白色剪影）
            VStack(spacing: 18) {
                Spacer(minLength: 16)
                callHeroAvatar(size: heroDiameter)
                    .animation(.spring(response: 0.35, dampingFraction: 0.84), value: session.showLiveCaptions)

                if session.showLiveCaptions {
                    liveCaptionsPanel
                        .frame(maxWidth: max(220, leftHalfW - 36))
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
                Spacer(minLength: 16)
            }
            .frame(width: leftHalfW)
            .frame(maxHeight: .infinity)

            // 右 50%：垂直居中信息头 + 原生 2×3 液态玻璃控制钮（或通话中拨号键盘）
            VStack(spacing: 0) {
                if let warning = networkWarningText {
                    networkWarningPill(warning: warning)
                        .padding(.top, 12)
                }

                Spacer(minLength: 16)

                callerHeaderBlock(titleFontSize: 34)
                    .padding(.horizontal, 16)
                    .padding(.bottom, session.showInCallKeypad ? 16 : 28)

                if session.showInCallKeypad {
                    VStack(spacing: 16) {
                        inCallKeypadGrid(buttonSize: inCallKeySize, spacing: inCallKeyGap)

                        HStack(spacing: 24) {
                            Spacer().frame(width: 56)

                            Button {
                                store.declineOrEndCall()
                            } label: {
                                Image(systemName: "phone.down.fill")
                                    .font(.system(size: inCallKeySize * 0.42, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: inCallKeySize + 4, height: inCallKeySize + 4)
                                    .glassEffect(.regular.tint(.red).interactive(), in: .circle)
                            }
                            .buttonStyle(.plain)

                            Button("隐藏") {
                                Haptics.light()
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                    store.activeCall?.showInCallKeypad = false
                                }
                            }
                            .font(.body.weight(.medium))
                            .foregroundStyle(.white)
                            .frame(width: 56)
                        }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                } else {
                    // 严格对齐 Apple iPhone Duo 官方通话 2×3 网格：[扬声器 / 录音 / 静音] + [更多 / 结束(红) / 拨号键盘]
                    VStack(spacing: 20) {
                        HStack(spacing: colGap) {
                            callControlTile(
                                title: "扬声器",
                                symbol: "speaker.wave.3.fill",
                                isSelected: session.isSpeakerOn,
                                activeIconColor: .black,
                                tileSize: tileSize
                            ) {
                                store.toggleActiveCallSpeaker()
                            }

                            recordingControlTile(tileSize: tileSize)

                            callControlTile(
                                title: "静音",
                                symbol: "mic.slash.fill",
                                isSelected: session.isMuted,
                                activeIconColor: .red,
                                tileSize: tileSize
                            ) {
                                store.toggleActiveCallMute()
                            }
                        }

                        HStack(spacing: colGap) {
                            moreControlMenuTile(tileSize: tileSize)

                            endCallTile(tileSize: tileSize)

                            callControlTile(
                                title: "拨号键盘",
                                symbol: "circle.grid.3x3.fill",
                                isSelected: session.showInCallKeypad,
                                activeIconColor: .black,
                                tileSize: tileSize
                            ) {
                                Haptics.light()
                                DTMFTonePlayer.warmUp()
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                    store.activeCall?.showInCallKeypad = true
                                }
                            }
                        }
                    }
                }

                Spacer(minLength: 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func verticalCallLayout(geo: GeometryProxy, showHeroAvatar: Bool) -> some View {
        let isCompactH = geo.size.height < 680
        let tileSize: CGFloat = isCompactH ? 64 : 74
        let tileColSpacing: CGFloat = isCompactH ? 20 : 26
        let tileRowSpacing: CGFloat = isCompactH ? 14 : 22
        let inCallKeySize: CGFloat = isCompactH ? 60 : 72
        let inCallKeyGap: CGFloat = isCompactH ? 16 : 22
        let endButtonSize: CGFloat = isCompactH ? 66 : 76

        return VStack(spacing: 0) {
            // 顶部：遵循方案 A，正常通话完全留白，仅网络异常时才浮现高透光提示胶囊
            if let warning = networkWarningText {
                networkWarningPill(warning: warning)
                    .padding(.top, 12)
            }

            if showHeroAvatar && !session.showInCallKeypad && !session.showLiveCaptions {
                callHeroAvatar(size: min(210, geo.size.width * 0.36))
                    .padding(.top, 26)
            }

            // 顶部居中通话计时 + 姓名/号码 + 归属地（紧凑屏自动微调上边距）
            callerHeaderBlock(titleFontSize: isCompactH ? 30 : 36)
                .padding(.top, showHeroAvatar ? 16 : (networkWarningText == nil ? (isCompactH ? 18 : 44) : 14))
                .padding(.horizontal, 24)

            Spacer(minLength: 10)

            if session.showInCallKeypad {
                inCallKeypadGrid(buttonSize: inCallKeySize, spacing: inCallKeyGap)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else if session.showLiveCaptions {
                liveCaptionsPanel
                    .frame(maxWidth: 460)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            Spacer(minLength: 12)

            // 底部 3×2 原生液态玻璃控制钮（6 颗全部正式版可落地）+ 居中挂断键
            VStack(spacing: isCompactH ? 18 : 28) {
                if !session.showInCallKeypad {
                    VStack(spacing: tileRowSpacing) {
                        HStack(spacing: tileColSpacing) {
                            callControlTile(
                                title: "扬声器",
                                symbol: "speaker.wave.3.fill",
                                isSelected: session.isSpeakerOn,
                                activeIconColor: .black,
                                tileSize: tileSize
                            ) {
                                store.toggleActiveCallSpeaker()
                            }

                            callControlTile(
                                title: "静音",
                                symbol: "mic.slash.fill",
                                isSelected: session.isMuted,
                                activeIconColor: .red,
                                tileSize: tileSize
                            ) {
                                store.toggleActiveCallMute()
                            }

                            callControlTile(
                                title: "拨号键盘",
                                symbol: "circle.grid.3x3.fill",
                                isSelected: session.showInCallKeypad,
                                activeIconColor: .black,
                                tileSize: tileSize
                            ) {
                                Haptics.light()
                                DTMFTonePlayer.warmUp()
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                    store.activeCall?.showInCallKeypad = true
                                    store.activeCall?.showLiveCaptions = false
                                }
                            }
                        }

                        HStack(spacing: tileColSpacing) {
                            recordingControlTile(tileSize: tileSize)

                            callControlTile(
                                title: "实时转写",
                                symbol: "captions.bubble.fill",
                                isSelected: session.showLiveCaptions,
                                activeIconColor: .blue,
                                tileSize: tileSize
                            ) {
                                store.toggleActiveCallLiveCaptions()
                            }

                            callControlTile(
                                title: "联系人",
                                symbol: "person.crop.circle",
                                isSelected: showingCallerSheet,
                                activeIconColor: .black,
                                tileSize: tileSize
                            ) {
                                Haptics.light()
                                showingCallerSheet = true
                            }
                        }
                    }
                }

                // 挂断键 & 隐藏拨号盘
                HStack(spacing: isCompactH ? 24 : 36) {
                    if session.showInCallKeypad {
                        Spacer()
                            .frame(width: 64)
                    }

                    Button {
                        store.declineOrEndCall()
                    } label: {
                        Image(systemName: "phone.down.fill")
                            .font(.system(size: isCompactH ? 26 : 30, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: endButtonSize, height: endButtonSize)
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
            .padding(.bottom, isCompactH ? 18 : 44)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 严格沿用已确认的联系人头像显示规则（照片圆角方图 / 已知无图零雾度晶莹液态玻璃+姓氏或首字母 / 陌生号码零雾度晶莹液态玻璃+白色人物剪影）
    @ViewBuilder
    private func callHeroAvatar(size: CGFloat) -> some View {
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
                    .padding(.horizontal, size * 0.08)
            }
        } else {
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

    private func networkWarningPill(warning: String) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(store.gateway.imsRegistered ? Color.yellow : Color.red)
                .frame(width: 7, height: 7)
            Text(warning)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .glassEffect(.clear, in: .capsule)
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private func callerHeaderBlock(titleFontSize: CGFloat) -> some View {
        VStack(spacing: 6) {
            if let connectedAt = session.connectedAt {
                TimelineView(.periodic(from: connectedAt, by: 1.0)) { context in
                    let elapsed = max(0, Int(context.date.timeIntervalSince(connectedAt)))
                    Text(NativeTimeFormatter.timerString(seconds: elapsed))
                        .font(.title3.monospacedDigit().weight(.medium))
                        .foregroundStyle(.white.opacity(0.80))
                }
            } else {
                Text("正在呼叫…")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.white.opacity(0.76))
            }

            Text(session.showInCallKeypad && !session.dtmfEntered.isEmpty ? session.dtmfEntered : session.displayName)
                .font(.system(size: titleFontSize, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.55)

            if !session.showInCallKeypad {
                Text(session.region)
                    .font(.title3.weight(.regular))
                    .foregroundStyle(.white.opacity(0.76))
            }
        }
    }

    private func moreControlMenuTile(tileSize: CGFloat) -> some View {
        let isActive = session.showLiveCaptions || showingCallerSheet
        return VStack(spacing: 8) {
            // 将 VStack 放在 Menu 外层，仅让 Menu 包裹正圆图标本身，彻底杜绝系统把「更多」标签挤上圆边导致图标偏移！
            Menu {
                Button {
                    store.toggleActiveCallLiveCaptions()
                } label: {
                    Label(
                        session.showLiveCaptions ? "关闭实时转写" : "实时转写",
                        systemImage: "captions.bubble.fill"
                    )
                }

                Button {
                    Haptics.light()
                    showingCallerSheet = true
                } label: {
                    Label("联系人名片", systemImage: "person.crop.circle")
                }
            } label: {
                ZStack {
                    if isActive {
                        Circle()
                            .fill(Color.white)
                            .glassEffect(.regular.interactive(), in: .circle)
                            .environment(\.colorScheme, .light)
                    } else {
                        Circle()
                            .fill(.clear)
                            .glassEffect(.clear.interactive(), in: .circle)
                    }

                    Image(systemName: "ellipsis")
                        .font(.system(size: tileSize * (27.0 / 74.0), weight: .semibold))
                        .foregroundStyle(isActive ? Color.blue : Color.white)
                        .environment(\.colorScheme, .light)
                        .allowsHitTesting(false)
                }
                .frame(width: tileSize, height: tileSize)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)

            Text("更多")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: tileSize + 8)
        }
    }

    private func endCallTile(tileSize: CGFloat) -> some View {
        Button {
            store.declineOrEndCall()
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(.clear)
                        .glassEffect(.regular.tint(.red).interactive(), in: .circle)

                    Image(systemName: "phone.down.fill")
                        .font(.system(size: tileSize * (28.0 / 74.0), weight: .semibold))
                        .foregroundStyle(.white)
                        .allowsHitTesting(false)
                }
                .frame(width: tileSize, height: tileSize)

                Text("结束")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: tileSize + 8)
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func recordingControlTile(tileSize: CGFloat) -> some View {
        if session.isRecording, let recStart = session.recordingStartedAt ?? session.connectedAt {
            TimelineView(.periodic(from: recStart, by: 1.0)) { ctx in
                let elapsed = max(0, Int(ctx.date.timeIntervalSince(recStart)))
                callControlTile(
                    verbatimTitle: NativeTimeFormatter.timerString(seconds: elapsed),
                    symbol: "record.circle",
                    isSelected: true,
                    activeIconColor: .red,
                    tileSize: tileSize
                ) {
                    store.toggleActiveCallRecording()
                }
            }
        } else {
            callControlTile(
                title: "录音",
                symbol: "record.circle",
                isSelected: session.isRecording,
                activeIconColor: .red,
                tileSize: tileSize
            ) {
                store.toggleActiveCallRecording()
            }
        }
    }

    /// 严格复刻系统通话页按钮：未激活 = 原生 .glassEffect(.clear.interactive()) + 白图标；
    /// 激活 = 纯白亮面圆盘（强制 .light 玻璃环境杜绝夜间模式发灰）+ 独立锐利语义色图标 + 原生 .interactive() 液态玻璃弹性
    private func callControlTile(
        title: LocalizedStringKey,
        symbol: String,
        isSelected: Bool,
        activeIconColor: Color,
        tileSize: CGFloat = 74,
        action: @escaping () -> Void
    ) -> some View {
        callControlTileBody(
            labelView: Text(title),
            symbol: symbol,
            isSelected: isSelected,
            activeIconColor: activeIconColor,
            tileSize: tileSize,
            action: action
        )
    }

    private func callControlTile(
        verbatimTitle: String,
        symbol: String,
        isSelected: Bool,
        activeIconColor: Color,
        tileSize: CGFloat = 74,
        action: @escaping () -> Void
    ) -> some View {
        callControlTileBody(
            labelView: Text(verbatimTitle),
            symbol: symbol,
            isSelected: isSelected,
            activeIconColor: activeIconColor,
            tileSize: tileSize,
            action: action
        )
    }

    private func callControlTileBody(
        labelView: Text,
        symbol: String,
        isSelected: Bool,
        activeIconColor: Color,
        tileSize: CGFloat,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    if isSelected {
                        Circle()
                            .fill(Color.white)
                            .glassEffect(.regular.interactive(), in: .circle)
                            .environment(\.colorScheme, .light)
                    } else {
                        Circle()
                            .fill(.clear)
                            .glassEffect(.clear.interactive(), in: .circle)
                    }

                    Image(systemName: symbol)
                        .font(.system(size: tileSize * (27.0 / 74.0), weight: .medium))
                        .foregroundStyle(isSelected ? activeIconColor : Color.white)
                        .environment(\.colorScheme, .light)
                        .allowsHitTesting(false)
                }
                .frame(width: tileSize, height: tileSize)

                labelView
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: tileSize + 8)
            }
        }
        .buttonStyle(.plain)
    }

    private var liveCaptionsPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("端侧实时语音转写", systemImage: "captions.bubble.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                Text("SFSpeech")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.65))
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if session.liveCaptionLines.isEmpty {
                        Text(session.liveCaptionStatusText ?? "请直接说话，端侧麦克风实时识别中…")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.76))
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
        .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(.horizontal, 22)
    }

    private func inCallKeypadGrid(buttonSize: CGFloat, spacing: CGFloat) -> some View {
        VStack(spacing: max(10, spacing * 0.65)) {
            ForEach(inCallKeys.indices, id: \.self) { row in
                HStack(spacing: spacing) {
                    ForEach(inCallKeys[row], id: \.0) { digit, letters in
                        KeypadGlassDigitButton(
                            digit: digit,
                            letters: letters,
                            buttonSize: buttonSize,
                            forceWhiteForeground: true,
                            useClearGlass: true,
                            onTouchDown: {
                                DTMFTonePlayer.play(for: digit)
                                store.activeCall?.dtmfEntered.append(digit)
                            },
                            onLongPressZero: nil
                        )
                    }
                }
            }
        }
    }
}

/// 通话中原生底部拉起名片 Sheet（严格区分已知联系人 & 未知联系人，复刻系统 iOS 27 原生样式与操作）
private struct InCallCallerCardSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let phoneNumber: String
    let displayName: String
    let region: String
    let matchedContact: PhoneContact?

    @State private var showingNewContactSheet = false
    @State private var showingAddToExisting = false
    @State private var showingShareSheet = false

    private var currentContact: PhoneContact? {
        store.contact(matching: phoneNumber) ?? matchedContact
    }

    private var cardBackground: Color {
        Color.white.opacity(colorScheme == .dark ? 0.10 : 0.15)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PosterMeshBackgroundView(imageData: currentContact?.avatarImageData)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        sheetHeroAvatar
                            .padding(.top, 8)

                        Text(currentContact?.name ?? displayName)
                            .font(.system(size: 28, weight: .bold))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .padding(.top, 16)
                            .padding(.horizontal, 24)

                        if currentContact == nil {
                            Text("未知号码")
                                .font(.caption.weight(.semibold))
                                .tracking(0.8)
                                .foregroundStyle(.white.opacity(0.76))
                                .padding(.top, 3)
                        }

                        // 4 颗 62pt 纯原生 .glassEffect(.clear.interactive(), in: .circle) 按钮
                        HStack(spacing: 10) {
                            sheetActionButton(symbol: "message.fill") {
                                dismiss()
                                store.openMessageFlow(phoneNumber: phoneNumber, displayName: currentContact?.name ?? displayName)
                            }
                            sheetActionButton(symbol: "phone.fill") {
                                dismiss()
                            }
                            sheetActionButton(symbol: "doc.on.doc.fill") {
                                UIPasteboard.general.string = phoneNumber
                                Haptics.success()
                                store.showToast("已复制号码 \(phoneNumber)", symbol: "doc.on.doc.fill")
                            }
                            sheetActionButton(
                                symbol: "star.fill",
                                iconColor: (currentContact?.isFavorite == true) ? Color(red: 1.0, green: 0.84, blue: 0.04) : .white
                            ) {
                                if let c = currentContact {
                                    store.toggleFavorite(c)
                                } else {
                                    showingNewContactSheet = true
                                }
                            }
                        }
                        .padding(.top, 18)

                        // 号码单卡
                        phoneCard
                            .padding(.top, 20)
                            .padding(.horizontal, 16)

                        // 未知联系人专属原生操作卡片（共享 / 新建联系人 / 添加到现有联系人）
                        if currentContact == nil {
                            unknownActionsCard
                                .padding(.top, 14)
                                .padding(.horizontal, 16)
                        }
                    }
                    .padding(.bottom, 36)
                }
                .scrollEdgeEffectStyle(.soft, for: .top)
            }
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // 左上角系统蓝圆形 ✓ 关闭钮（对齐 iOS 27 原生 Sheet 截图）
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "checkmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.blue)
                }

                if currentContact != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("编辑") {
                            showingNewContactSheet = true
                        }
                        .fontWeight(.medium)
                    }
                }
            }
            .sheet(isPresented: $showingNewContactSheet) {
                SystemNewContactSheet(
                    prefillName: currentContact?.name,
                    prefillPhone: phoneNumber
                ) { created in
                    showingNewContactSheet = false
                    if let created {
                        store.addContact(created)
                        store.activeCall?.displayName = created.name
                    }
                }
                .ignoresSafeArea()
            }
            .sheet(isPresented: $showingAddToExisting) {
                InCallAddToExistingSheet(phoneNumber: phoneNumber) { target in
                    store.addPhoneNumber(phoneNumber, toContactID: target.id)
                    store.activeCall?.displayName = target.name
                    showingAddToExisting = false
                }
            }
            .sheet(isPresented: $showingShareSheet) {
                let shareItems: [Any] = {
                    if let url = SystemContactsLoader.shared.exportVCardFile(
                        systemIdentifier: currentContact?.systemIdentifier,
                        fallbackName: currentContact?.name ?? displayName,
                        fallbackPhones: currentContact?.allPhoneNumbers ?? [LabeledPhoneNumber(label: "手机", number: phoneNumber)]
                    ) {
                        return [url]
                    }
                    return ["\(currentContact?.name ?? displayName)\n\(phoneNumber)"]
                }()
                NativeShareSheet(items: shareItems)
                    .presentationDetents([.medium, .large])
            }
        }
    }

    @ViewBuilder
    private var sheetHeroAvatar: some View {
        if let contact = currentContact, let data = contact.avatarImageData, let uiImage = PosterPaletteExtractor.cachedImage(for: data) {
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFill()
                .frame(width: 210, height: 210)
                .clipShape(RoundedRectangle(cornerRadius: 48, style: .continuous))
        } else if let contact = currentContact {
            CrystalLensAvatarCircle(size: 210) {
                Text(contact.resolvedMonogram)
                    .font(.system(size: 86, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.95))
            }
        } else {
            CrystalLensAvatarCircle(size: 210) {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .scaledToFit()
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .clear)
                    .frame(width: 200, height: 200)
            }
        }
    }

    private func sheetActionButton(symbol: String, iconColor: Color = .white, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(iconColor)
                .frame(width: 60, height: 60)
        }
        .buttonStyle(.plain)
        .glassEffect(.clear.interactive(), in: .circle)
    }

    private var phoneCard: some View {
        let numbers = currentContact?.allPhoneNumbers ?? [LabeledPhoneNumber(label: "电话", number: phoneNumber)]
        return VStack(spacing: 0) {
            ForEach(Array(numbers.enumerated()), id: \.element.id) { idx, entry in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.label)
                            .font(.system(size: 14))
                            .foregroundStyle(.white.opacity(0.84))
                        Text(entry.number)
                            .font(.system(size: 17))
                            .foregroundStyle(.white)
                    }
                    Spacer()
                    Image(systemName: "phone.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, minHeight: 65, alignment: .leading)

                if idx < numbers.count - 1 {
                    Rectangle()
                        .fill(.white.opacity(0.16))
                        .frame(height: 0.5)
                        .padding(.horizontal, 20)
                }
            }
        }
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var unknownActionsCard: some View {
        VStack(spacing: 0) {
            actionRow("共享联系人") {
                showingShareSheet = true
            }
            Rectangle().fill(.white.opacity(0.16)).frame(height: 0.5).padding(.horizontal, 20)
            actionRow("新建联系人") {
                showingNewContactSheet = true
            }
            Rectangle().fill(.white.opacity(0.16)).frame(height: 0.5).padding(.horizontal, 20)
            actionRow("添加到现有联系人") {
                showingAddToExisting = true
            }
        }
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func actionRow(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.body)
                    .foregroundStyle(.white)
                Spacer()
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct InCallAddToExistingSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let phoneNumber: String
    let onSelect: (PhoneContact) -> Void

    var body: some View {
        NavigationStack {
            List(store.contacts) { contact in
                Button {
                    onSelect(contact)
                } label: {
                    HStack(spacing: 12) {
                        ContactAvatarView(contact: contact, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(contact.name)
                                .font(.body.weight(.medium))
                                .foregroundStyle(.primary)
                            Text(contact.phoneNumber)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("添加到现有联系人")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }
}
