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
            let fullW = geo.size.width + geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing
            let fullH = geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom
            let aspectRatio = max(fullW, fullH) / max(min(fullW, fullH), 1)
            // 仅在 iPhone Duo 全三态（折叠外屏 466×678 / 展开竖屏 669×951 / 展开横屏 951×669）启用折叠机专属通话布局；
            // 直板机 iPhone（如 iPhone 18 Pro 402×874，短边 < 450pt 且长宽比 ~2.17）绝不命中，100% 保持直板机原逻辑！
            let isDuoDevice = (horizontalSizeClass == .regular)
                || (geo.safeAreaInsets.trailing >= 44)
                || (min(fullW, fullH) >= 450 && aspectRatio < 1.75)
            let isDuoLandscape = isDuoDevice && (fullW > fullH)

            ZStack {
                // 严格保留 2 种日/夜自适应原生背景逻辑：有联系人照片 -> 全屏照片实时高斯模糊；其余 -> 日/夜自适应 3×3 MeshGradient 海报
                PosterMeshBackgroundView(
                    imageData: matchedContact?.avatarImageData,
                    blurPhotoForCallScreen: true
                )

                if isDuoLandscape {
                    duoLandscapeCallLayout(geo: geo, fullW: fullW, fullH: fullH)
                        .ignoresSafeArea()
                } else if isDuoDevice {
                    duoVerticalCallLayout(geo: geo, fullW: fullW, fullH: fullH)
                        .ignoresSafeArea()
                } else {
                    candybarCallLayout(geo: geo)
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

    /// iPhone Duo 折叠态（466×678，703×1024）与展开竖屏（669×951，720×1024）专属通话布局：
    /// 忽略四周 SafeArea 后直接按物理全屏 fullW / fullH 百分比点对点对齐 Apple 官方截图：
    /// - 折叠态：标题中心 12.4%H，头像 20.4%..58.5%H (38.1%H)，键径 11.7%H，列距心 24.0%W，Row 1 中心 67.8%H，Row 2 中心 85.2%H / 底 91.0%H
    /// - 展开竖屏：标题中心 12.1%H，头像 22.6%..63.9%H (41.3%H)，键径 9.4%H，列距心 20.9%W，Row 1 中心 75.2%H，Row 2 中心 88.8%H / 底 93.5%H
    private func duoVerticalCallLayout(geo: GeometryProxy, fullW: CGFloat, fullH: CGFloat) -> some View {
        let isUnfoldedPortrait = fullW >= 550
        let tileLabelFootprint: CGFloat = 28 // 8pt 间距 + 20pt 标签槽

        let tileSize: CGFloat = isUnfoldedPortrait
            ? min(92, max(76, floor(fullH * 0.094)))
            : min(82, max(66, floor(fullH * 0.117)))
        let colGap: CGFloat = isUnfoldedPortrait
            ? max(34, floor(fullW * 0.209) - tileSize)
            : max(24, floor(fullW * 0.240) - tileSize)
        let rowGap: CGFloat = isUnfoldedPortrait
            ? max(10, floor(fullH * 0.136) - tileSize - tileLabelFootprint)
            : max(8, floor(fullH * 0.173) - tileSize - tileLabelFootprint)

        let heroDiameter: CGFloat = session.showLiveCaptions
            ? min(isUnfoldedPortrait ? 200 : 140, fullH * 0.22)
            : (isUnfoldedPortrait
                ? min(404, min(fullW * 0.60, floor(fullH * 0.413)))
                : min(266, min(fullW * 0.56, floor(fullH * 0.381))))

        let headerTopPad: CGFloat = isUnfoldedPortrait
            ? floor(fullH * 0.068)
            : floor(fullH * 0.048)
        let headerToAvatarPad: CGFloat = isUnfoldedPortrait
            ? floor(fullH * 0.050)
            : floor(fullH * 0.004)
        let bottomPad: CGFloat = isUnfoldedPortrait
            ? max(18, floor(fullH * 0.065) - tileLabelFootprint)
            : max(16, floor(fullH * 0.090) - tileLabelFootprint)

        let inCallKeySize: CGFloat = isUnfoldedPortrait ? 78 : 66
        let inCallKeyGap: CGFloat = isUnfoldedPortrait ? 24 : 18

        return VStack(spacing: 0) {
            callerHeaderBlock(
                titleFontSize: isUnfoldedPortrait ? 38 : 35,
                hideRegionWhenConnected: true
            )
            .padding(.top, headerTopPad)
            .padding(.horizontal, 24)

            if session.showInCallKeypad {
                Spacer(minLength: 10)
                inCallKeypadGrid(buttonSize: inCallKeySize, spacing: inCallKeyGap)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                Spacer(minLength: 12)
            } else {
                VStack(spacing: 16) {
                    callHeroAvatar(size: heroDiameter)
                        .animation(.spring(response: 0.35, dampingFraction: 0.84), value: session.showLiveCaptions)

                    if session.showLiveCaptions {
                        liveCaptionsPanel
                            .frame(maxWidth: min(460, fullW - 44))
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
                .padding(.top, headerToAvatarPad)

                Spacer(minLength: 8)
            }

            if session.showInCallKeypad {
                HStack(spacing: isUnfoldedPortrait ? 36 : 26) {
                    Spacer().frame(width: 60)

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
                    .frame(width: 60)
                }
                .padding(.bottom, max(28, bottomPad + 10))
            } else {
                duoTwoByThreeControlGrid(tileSize: tileSize, colGap: colGap, rowGap: rowGap)
                    .padding(.bottom, bottomPad)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .top) {
            if let warning = networkWarningText {
                networkWarningPill(warning: warning)
                    .padding(.top, max(geo.safeAreaInsets.top + 6, 12))
            }
        }
    }

    /// iPhone Duo 展开横屏通话布局（951×669，1024×720，点对点复刻 Apple 官方横屏截图）：
    /// - 左 50%：头像中心 (25.0%W, 50.0%H)，直径 54.3%H (22.8%..77.1%H)
    /// - 右 50%：整体水平居中于 75.0%W，顶起点 25.0%H（标题中心 32.4%H），键径 11.9%H，列距心 11.9%W，行距心 18.0%H（Row 1 中心 45.5%H，Row 2 中心 63.5%H / 底 69.5%H）
    private func duoLandscapeCallLayout(geo: GeometryProxy, fullW: CGFloat, fullH: CGFloat) -> some View {
        let leftHalfW = max(260, floor(fullW * 0.5))
        let rightHalfW = max(260, fullW - leftHalfW)
        let tileLabelFootprint: CGFloat = 28

        let heroDiameter = session.showLiveCaptions
            ? min(200, max(140, fullH * 0.30))
            : min(372, max(210, min(leftHalfW * 0.77, floor(fullH * 0.543))))
        let tileSize = min(82, max(64, min(floor((rightHalfW - 96) / 3), floor(fullH * 0.119))))
        let colGap = min(38, max(18, floor(fullW * 0.119) - tileSize))
        let rowGap = max(10, floor(fullH * 0.180) - tileSize - tileLabelFootprint)
        let rightTopAnchor = max(48, floor(fullH * 0.250))

        let inCallKeySize = min(64, max(48, floor((fullH - 220) / 5.4)))
        let inCallKeyGap = min(20, max(12, inCallKeySize * 0.28))

        return HStack(spacing: 0) {
            // 左 50%：严格沿用已确认的统一联系人头像显示规则（垂直居中 50.0%H）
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

            // 右 50%：按实测 25.0%H 锚定顶起点，使标题与 2×3 按钮重心精确贴合官方 32.4% / 45.5% / 63.5%H
            VStack(spacing: 0) {
                if session.showInCallKeypad {
                    Spacer(minLength: 20)

                    callerHeaderBlock(titleFontSize: 36, hideRegionWhenConnected: true)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 14)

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

                    Spacer(minLength: 20)
                } else {
                    callerHeaderBlock(titleFontSize: 36, hideRegionWhenConnected: true)
                        .padding(.top, rightTopAnchor)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 6)

                    duoTwoByThreeControlGrid(tileSize: tileSize, colGap: colGap, rowGap: rowGap)

                    Spacer(minLength: 16)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlay(alignment: .top) {
            if let warning = networkWarningText {
                networkWarningPill(warning: warning)
                    .padding(.top, max(geo.safeAreaInsets.top + 6, 12))
            }
        }
    }

    /// iPhone Duo 统一 2×3 原生液态玻璃控制网格（折叠态 / 展开竖屏 / 展开横屏三态严格一致）
    private func duoTwoByThreeControlGrid(tileSize: CGFloat, colGap: CGFloat, rowGap: CGFloat) -> some View {
        VStack(spacing: rowGap) {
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

    /// 直板机（iPhone 18 Pro 等）原始通话布局：100% 保持既有逻辑不变
    private func candybarCallLayout(geo: GeometryProxy) -> some View {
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

            // 顶部居中通话计时 + 姓名/号码 + 归属地（直板机原逻辑不变）
            callerHeaderBlock(titleFontSize: isCompactH ? 30 : 36, hideRegionWhenConnected: false)
                .padding(.top, networkWarningText == nil ? (isCompactH ? 18 : 44) : 14)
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

    private func callerHeaderBlock(titleFontSize: CGFloat, hideRegionWhenConnected: Bool) -> some View {
        let shouldShowRegion = !session.showInCallKeypad
            && !session.region.isEmpty
            && (!hideRegionWhenConnected || session.connectedAt == nil)

        return VStack(spacing: 6) {
            if let connectedAt = session.connectedAt {
                TimelineView(.periodic(from: connectedAt, by: 1.0)) { context in
                    let elapsed = max(0, Int(context.date.timeIntervalSince(connectedAt)))
                    Text(NativeTimeFormatter.timerString(seconds: elapsed))
                        .font(.title2.monospacedDigit().weight(.medium))
                        .foregroundStyle(.white.opacity(0.80))
                }
            } else {
                Text("正在呼叫…")
                    .font(.title2.weight(.medium))
                    .foregroundStyle(.white.opacity(0.76))
            }

            Text(session.showInCallKeypad && !session.dtmfEntered.isEmpty ? session.dtmfEntered : session.displayName)
                .font(.system(size: titleFontSize, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.55)

            if !session.showInCallKeypad {
                // 始终保留归属地行占位高度，接通后仅通过 opacity 淡出，确保全形态下拨打中 -> 接通中头像与全部按钮 0.0pt 位移！
                Text(session.region.isEmpty ? " " : session.region)
                    .font(.title3.weight(.regular))
                    .foregroundStyle(.white.opacity(0.76))
                    .opacity(shouldShowRegion ? 1 : 0)
                    .accessibilityHidden(!shouldShowRegion)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: session.connectedAt != nil)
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

            Color.clear
                .frame(width: tileSize, height: 20)
                .overlay {
                    Text("更多")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(width: tileSize + 22)
                }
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

                Color.clear
                    .frame(width: tileSize, height: 20)
                    .overlay {
                        Text("结束")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.92))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .frame(width: tileSize + 22)
                    }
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

                Color.clear
                    .frame(width: tileSize, height: 20)
                    .overlay {
                        labelView
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.white.opacity(0.92))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .frame(width: tileSize + 22)
                    }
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
