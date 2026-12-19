import SwiftUI

private struct ScrollBounceState: Equatable {
    var topOverscroll: CGFloat = 0
    var bottomOverscroll: CGFloat = 0
}

struct ConversationDetailView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let conversationID: UUID
    var isSplitDetailPane: Bool = false

    @State private var draftText: String = ""
    @State private var selectedContactForDetail: PhoneContact?
    @State private var bounceState = ScrollBounceState()
    @FocusState private var isComposerFocused: Bool

    private var conversation: SMSConversation? {
        store.conversations.first(where: { $0.id == conversationID })
    }

    var body: some View {
        Group {
            if let conversation {
                // 动态读取视图实时安全区：
                // - 传统直板机（如 iPhone 18 Pro）：顶部水平导航栏安全区 >= 80pt，头像顶缘精确对齐左上角返回键；
                // - iPhone Duo（折叠外屏/内屏右侧竖排系统栏）：顶部无水平导航栏，改由原生 .safeAreaInset(edge: .top) 自动为滚动内容留出精准高度，彻底零重叠！
                GeometryReader { rootGeo in
                    let fullW = rootGeo.size.width + rootGeo.safeAreaInsets.leading + rootGeo.safeAreaInsets.trailing
                    let fullH = rootGeo.size.height + rootGeo.safeAreaInsets.top + rootGeo.safeAreaInsets.bottom
                    let aspectRatio = max(fullW, fullH) / max(min(fullW, fullH), 1)
                    let isRegularSplit = isSplitDetailPane
                    let isFoldedDuo = (!isRegularSplit && rootGeo.safeAreaInsets.trailing >= 44)
                    let isUnfoldedPortrait = (!isRegularSplit && !isFoldedDuo && (horizontalSizeClass == .regular || (min(fullW, fullH) >= 450 && aspectRatio < 1.75)))
                    let usesDuoCompactPill = (isRegularSplit || isFoldedDuo || isUnfoldedPortrait)
                    let hasTopHorizontalNavBar = !usesDuoCompactPill && rootGeo.safeAreaInsets.top >= 80
                    let topAnchorOffset = max(rootGeo.safeAreaInsets.top - 44, 16)
                    // 严格复刻官方三态信息对话页截图（折叠外屏 / 展开竖屏 / 展开横屏）：
                    // - 三态 iPhone Duo 统一在左上角悬浮原生横向液态玻璃胶囊（[36pt 圆形头像 + 名称 + ›]，46pt 高），气泡平滑滚入胶囊下方；
                    //   展开竖屏自动让出左上角系统返回键（leading 76pt），折叠外屏与展开横屏紧贴左侧（leading 18pt）；
                    // - 直板机 iPhone 18 Pro 保持 60pt 头像压叠 32pt 居中胶囊不变！
                    let duoPillLeading: CGFloat = isUnfoldedPortrait ? 76 : 18
                    let extraScrollClearance: CGFloat = usesDuoCompactPill
                        ? max(16, 76 - rootGeo.safeAreaInsets.top)
                        : (hasTopHorizontalNavBar
                            ? max(14, (topAnchorOffset + 87) - rootGeo.safeAreaInsets.top + 8)
                            : 6)

                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 3) {
                                Color.clear
                                    .frame(height: extraScrollClearance)

                                // 顶部短信渠道说明（与 iOS 27 信息风格一致）
                                VStack(spacing: 3) {
                                    Text("短信 · 中国联通")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.secondary)
                                    if let firstDate = conversation.messages.first?.date {
                                        Text(NativeTimeFormatter.detailDateTime(for: firstDate))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.top, 6)
                                .padding(.bottom, 12)

                                let totalCount = conversation.messages.count
                                ForEach(Array(conversation.messages.enumerated()), id: \.element.id) { idx, msg in
                                    let isLastInGroup: Bool = {
                                        guard idx + 1 < totalCount else { return true }
                                        return conversation.messages[idx + 1].isFromMe != msg.isFromMe
                                    }()

                                    let showsTimeHeader: Bool = {
                                        guard idx > 0 else { return false }
                                        let prevDate = conversation.messages[idx - 1].date
                                        return msg.date.timeIntervalSince(prevDate) > 1800
                                    }()

                                    if showsTimeHeader {
                                        Text(NativeTimeFormatter.detailDateTime(for: msg.date))
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(.secondary)
                                            .padding(.top, 12)
                                            .padding(.bottom, 6)
                                    }

                                    MessageBubbleRow(
                                        message: msg,
                                        showsTail: isLastInGroup,
                                        isLastOverall: idx == totalCount - 1,
                                        onCopyOTP: { code in
                                            store.copyVerificationCode(code, sender: conversation.senderName)
                                        }
                                    )
                                    .offset(y: springCollisionOffset(index: idx, total: totalCount))
                                    .animation(
                                        .interactiveSpring(
                                            response: 0.28 + Double(min(idx, 8)) * 0.014,
                                            dampingFraction: 0.66
                                        ),
                                        value: bounceState
                                    )
                                    .transition(
                                        .asymmetric(
                                            insertion: .scale(
                                                scale: 0.42,
                                                anchor: msg.isFromMe ? .bottomTrailing : .bottomLeading
                                            )
                                            .combined(with: .opacity)
                                            .combined(with: .offset(y: 16)),
                                            removal: .opacity
                                        )
                                    )
                                    .id(msg.id)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.bottom, 14)
                        }
                        .scrollDismissesKeyboard(.interactively)
                        .scrollEdgeEffectStyle(.soft, for: .top)
                        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
                        // 监听到顶/到底越界拉伸量，驱动气泡间弹簧撞击挤压与反弹
                        .onScrollGeometryChange(for: ScrollBounceState.self) { geo in
                            let topEdge = -geo.contentInsets.top
                            let topOver = max(0, topEdge - geo.contentOffset.y)
                            let maxOffsetY = max(topEdge, geo.contentSize.height - geo.containerSize.height + geo.contentInsets.bottom)
                            let bottomOver = max(0, geo.contentOffset.y - maxOffsetY)
                            return ScrollBounceState(
                                topOverscroll: (min(topOver, 110)).rounded(),
                                bottomOverscroll: (min(bottomOver, 110)).rounded()
                            )
                        } action: { _, newState in
                            bounceState = newState
                        }
                        .safeAreaInset(edge: .top, spacing: 0) {
                            if !usesDuoCompactPill && !hasTopHorizontalNavBar {
                                floatingContactHeader(for: conversation)
                                    .padding(.top, 8)
                                    .padding(.bottom, 4)
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .safeAreaInset(edge: .bottom) {
                            liquidGlassComposerBar(conversation: conversation)
                        }
                        .overlay(alignment: .top) {
                            if hasTopHorizontalNavBar {
                                VStack(spacing: 0) {
                                    floatingContactHeader(for: conversation)
                                        .padding(.top, topAnchorOffset)
                                    Spacer(minLength: 0)
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                                .ignoresSafeArea(edges: .top)
                            }
                        }
                        .overlay(alignment: .topLeading) {
                            if usesDuoCompactPill {
                                HStack(spacing: 0) {
                                    splitCompactContactHeader(for: conversation)
                                    Spacer(minLength: 24)
                                }
                                .padding(.top, 24)
                                .padding(.leading, duoPillLeading)
                                .ignoresSafeArea(edges: .top)
                            }
                        }
                        .onChange(of: conversation.messages.count) { _, _ in
                            if let lastID = conversation.messages.last?.id {
                                withAnimation(.spring(response: 0.36, dampingFraction: 0.80)) {
                                    proxy.scrollTo(lastID, anchor: .bottom)
                                }
                            }
                        }
                        .onAppear {
                            // 仅在单栏推入时立即标为已读；横屏展开双栏自动挂载默认预览页时不在开合帧内改动 Tab badge
                            if !isSplitDetailPane {
                                store.markConversationRead(conversationID)
                            }
                            if let lastID = conversation.messages.last?.id {
                                proxy.scrollTo(lastID, anchor: .bottom)
                            }
                        }
                    }
                }
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(isSplitDetailPane ? .hidden : .automatic, for: .navigationBar)
                .navigationDestination(item: $selectedContactForDetail) { contact in
                    ContactDetailView(contact: contact)
                }
            } else {
                ContentUnavailableView("对话不存在", systemImage: "message.fill")
            }
        }
    }

    /// iPhone Duo 展开态双栏右侧对话窗顶部悬浮原生液态玻璃联系人胶囊：
    /// 紧贴内容自适应宽度（[32pt 圆形头像 + 名称 + ›]），绝不拉伸变形或压缩成圆球，100% 跟随日夜切换
    @ViewBuilder
    private func splitCompactContactHeader(for conversation: SMSConversation) -> some View {
        let matchedContact = store.contact(matching: conversation.phoneNumber)
        Button {
            selectedContactForDetail = store.resolveContact(for: conversation)
        } label: {
            HStack(alignment: .center, spacing: 8) {
                if let matchedContact {
                    ContactAvatarView(contact: matchedContact, size: 36, forceCircle: true)
                } else if conversation.isServiceSender {
                    ContactAvatarView(
                        initials: conversation.avatarInitials,
                        symbol: conversation.avatarSymbol,
                        size: 36
                    )
                } else {
                    ContactAvatarView(initials: "", size: 36, isUnknownCaller: true)
                }

                Text(conversation.senderName)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.leading, 6)
            .padding(.trailing, 14)
            .frame(height: 46)
            .contentShape(Capsule())
            .glassEffect(.regular.interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func floatingContactHeader(for conversation: SMSConversation) -> some View {
        let matchedContact = store.contact(matching: conversation.phoneNumber)
        Button {
            selectedContactForDetail = store.resolveContact(for: conversation)
        } label: {
            // 严格按 iPhone 18 Pro 原生实测：60pt 头像叠在 32pt 液态玻璃胶囊上方（zIndex 2 > 1），向下压叠 5pt
            VStack(spacing: -5) {
                Group {
                    if let matchedContact {
                        ContactAvatarView(contact: matchedContact, size: 60)
                    } else if conversation.isServiceSender {
                        ContactAvatarView(
                            initials: conversation.avatarInitials,
                            symbol: conversation.avatarSymbol,
                            size: 60
                        )
                    } else {
                        ContactAvatarView(initials: "", size: 60, isUnknownCaller: true)
                    }
                }
                .zIndex(2)

                HStack(spacing: 4) {
                    Text(conversation.senderName)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 2)
                .padding(.horizontal, 14)
                .frame(height: 32)
                .glassEffect(.regular.interactive(), in: .capsule)
                .zIndex(1)
            }
        }
        .buttonStyle(.plain)
    }

    /// 模拟原生信息 App 滑到顶/底时气泡之间的连锁弹簧压缩与回弹
    private func springCollisionOffset(index: Int, total: Int) -> CGFloat {
        guard total > 1 else { return 0 }
        if bounceState.topOverscroll > 0 {
            let depth = CGFloat(index) / CGFloat(max(total - 1, 1))
            return bounceState.topOverscroll * 0.24 * depth
        }
        if bounceState.bottomOverscroll > 0 {
            let depth = CGFloat(total - 1 - index) / CGFloat(max(total - 1, 1))
            return -bounceState.bottomOverscroll * 0.24 * depth
        }
        return 0
    }

    private func liquidGlassComposerBar(conversation: SMSConversation) -> some View {
        GlassEffectContainer(spacing: 10) {
            HStack(alignment: .bottom, spacing: 10) {
                Menu {
                    Button {
                        draftText = "查话费"
                    } label: {
                        Label("快捷填充「查话费」", systemImage: "yensign.circle")
                    }
                    Button {
                        draftText = "同意 24"
                    } label: {
                        Label("快捷填充「同意 24」", systemImage: "checkmark.bubble")
                    }
                    Button {
                        draftText = "我现在在香港，稍后联系您。"
                    } label: {
                        Label("快捷回复「稍后联系」", systemImage: "text.bubble")
                    }
                    Button {
                        store.simulateIncomingOTPSMS()
                    } label: {
                        Label("模拟收到新验证码", systemImage: "key.fill")
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(width: 38, height: 38)
                        .glassEffect(.regular.interactive(), in: .circle)
                }

                HStack(alignment: .bottom, spacing: 8) {
                    TextField("短信 · 中国联通", text: $draftText, axis: .vertical)
                        .lineLimit(1...5)
                        .focused($isComposerFocused)
                        .font(.body)
                        .padding(.leading, 14)
                        .padding(.vertical, 9)

                    let canSend = !draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    if canSend {
                        Button {
                            let content = draftText
                            draftText = ""
                            store.sendMessage(to: conversation.id, text: content)
                        } label: {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 30, height: 30)
                                .background(Color(red: 0.18, green: 0.82, blue: 0.35), in: Circle())
                        }
                        .padding(.trailing, 5)
                        .padding(.bottom, 4)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                    } else {
                        Button {
                            Haptics.light()
                            store.showToast("语音输入将在正式版中启用", symbol: "waveform")
                        } label: {
                            Image(systemName: "waveform")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(.secondary)
                                .frame(width: 30, height: 30)
                        }
                        .padding(.trailing, 5)
                        .padding(.bottom, 4)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                    }
                }
                .animation(.spring(response: 0.25, dampingFraction: 0.8), value: draftText.isEmpty)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 10)
        }
    }
}

private struct MessageBubbleRow: View {
    let message: SMSMessage
    let showsTail: Bool
    let isLastOverall: Bool
    let onCopyOTP: (String) -> Void

    private let iosSMSGreen = Color(red: 0.18, green: 0.82, blue: 0.35)

    var body: some View {
        VStack(alignment: message.isFromMe ? .trailing : .leading, spacing: 5) {
            HStack {
                if message.isFromMe { Spacer(minLength: 62) }

                Text(attributedBody)
                    .font(.body)
                    .foregroundStyle(message.isFromMe ? .white : .primary)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8.5)
                    .padding(message.isFromMe ? .trailing : .leading, showsTail ? 5.5 : 0)
                    .background(
                        MessageBubbleShape(isFromMe: message.isFromMe, showsTail: showsTail)
                            .fill(message.isFromMe ? iosSMSGreen : Color(uiColor: .secondarySystemFill))
                    )

                if !message.isFromMe { Spacer(minLength: 62) }
            }

            if !message.isFromMe, let code = message.verificationCode {
                Button {
                    onCopyOTP(code)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "key.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.blue)
                        Text("复制验证码 \(code)")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.primary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .capsule)
                .padding(.leading, 8)
            }

            if isLastOverall, message.isFromMe, let status = message.deliveryStatus {
                Text(status)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.trailing, 10)
            }
        }
        .padding(.bottom, showsTail ? 5 : 1)
    }

    private var attributedBody: AttributedString {
        var attr = AttributedString(message.text)
        if !message.isFromMe,
           let code = message.verificationCode,
           let range = attr.range(of: code) {
            attr[range].underlineStyle = .single
            attr[range].font = .body.weight(.medium)
        }
        return attr
    }
}
