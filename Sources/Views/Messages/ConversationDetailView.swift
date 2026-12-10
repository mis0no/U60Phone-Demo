import SwiftUI

private struct ScrollBounceState: Equatable {
    var topOverscroll: CGFloat = 0
    var bottomOverscroll: CGFloat = 0
}

struct ConversationDetailView: View {
    @Environment(AppStore.self) private var store
    let conversationID: UUID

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
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 3) {
                            // 顶部悬浮头像+胶囊底缘位于 y≈146pt（安全区 106pt 下方仅需 42pt 留白）
                            Color.clear
                                .frame(height: 44)

                            // 顶部短信渠道说明（与 iOS 27 信息风格一致）
                            VStack(spacing: 3) {
                                Text("短信 · 中国联通")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                                if let firstDate = conversation.messages.first?.date {
                                    Text(NativeTimeFormatter.detailDateTime(for: firstDate))
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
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
                                        .font(.caption2)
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
                        // 量化为 1pt 步长，兼顾顺滑与性能
                        return ScrollBounceState(
                            topOverscroll: (min(topOver, 110)).rounded(),
                            bottomOverscroll: (min(bottomOver, 110)).rounded()
                        )
                    } action: { _, newState in
                        bounceState = newState
                    }
                    .safeAreaInset(edge: .bottom) {
                        liquidGlassComposerBar(conversation: conversation)
                    }
                    // 严格对齐 iPhone 18 Pro 原生信息对话页顶栏实测坐标：
                    // 用撑满顶部的容器 + .ignoresSafeArea(edges: .top) 锚定到屏幕 y=0，再下移 statusBarTopInset（~62pt），
                    // 确保 58pt 头像顶缘与左上角返回键顶缘完全齐平，且不遮挡左右按钮及列表触摸！
                    .overlay(alignment: .top) {
                        VStack(spacing: 0) {
                            floatingContactHeader(for: conversation)
                                .padding(.top, Self.statusBarTopInset)
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .ignoresSafeArea(edges: .top)
                    }
                    .onChange(of: conversation.messages.count) { _, _ in
                        if let lastID = conversation.messages.last?.id {
                            withAnimation(.spring(response: 0.36, dampingFraction: 0.80)) {
                                proxy.scrollTo(lastID, anchor: .bottom)
                            }
                        }
                    }
                    .onAppear {
                        store.markConversationRead(conversationID)
                        if let lastID = conversation.messages.last?.id {
                            proxy.scrollTo(lastID, anchor: .bottom)
                        }
                    }
                }
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    // 右侧电话按钮保留一键拨号功能（左侧返回键与右侧电话键均保持纯原生导航栏液态玻璃）
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            store.startOutgoingCall(
                                name: conversation.senderName,
                                number: conversation.phoneNumber
                            )
                        } label: {
                            Image(systemName: "phone.fill")
                                .foregroundStyle(.blue)
                        }
                    }
                }
                .navigationDestination(item: $selectedContactForDetail) { contact in
                    ContactDetailView(contact: contact)
                }
            } else {
                ContentUnavailableView("对话不存在", systemImage: "message.fill")
            }
        }
    }

    /// 读取当前窗口真实状态栏安全区高度（iPhone 18 Pro = 62pt），确保头像顶缘与左上角返回键完全齐平
    private static var statusBarTopInset: CGFloat {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let keyWindow = scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first?.windows.first
        let top = keyWindow?.safeAreaInsets.top ?? 59
        return max(top, 44)
    }

    @ViewBuilder
    private func floatingContactHeader(for conversation: SMSConversation) -> some View {
        let matchedContact = store.contact(matching: conversation.phoneNumber)
        Button {
            selectedContactForDetail = store.resolveContact(for: conversation)
        } label: {
            VStack(spacing: -4) {
                Group {
                    if let matchedContact {
                        ContactAvatarView(contact: matchedContact, size: 58)
                    } else if conversation.isServiceSender {
                        ContactAvatarView(
                            initials: conversation.avatarInitials,
                            symbol: conversation.avatarSymbol,
                            size: 58
                        )
                    } else {
                        ContactAvatarView(initials: "", size: 58, isUnknownCaller: true)
                    }
                }
                .zIndex(1)

                HStack(spacing: 4) {
                    Text(conversation.senderName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 13)
                .frame(height: 28)
                .glassEffect(.regular.interactive(), in: .capsule)
                .zIndex(2)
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
