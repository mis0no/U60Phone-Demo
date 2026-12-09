import SwiftUI

enum MessageFilterMode: String, CaseIterable {
    case all = "所有信息"
    case otp = "验证码"
    case unread = "未读信息"
    case known = "已知联系人"
}

struct MessagesView: View {
    @Environment(AppStore.self) private var store
    @State private var filterMode: MessageFilterMode = .all
    @State private var selectedConversationID: UUID?
    @State private var showingNewMessageSheet = false
    @State private var tabBarVisibility: Visibility = .visible

    private var pinnedConversations: [SMSConversation] {
        guard filterMode == .all else { return [] }
        return store.conversations.filter(\.isPinned)
    }

    private var listConversations: [SMSConversation] {
        switch filterMode {
        case .all:
            return store.conversations.filter { !$0.isPinned }
        case .otp:
            return store.conversations.filter { $0.latestVerificationCode != nil }
        case .unread:
            return store.conversations.filter { $0.unreadCount > 0 }
        case .known:
            return store.conversations.filter { !$0.isServiceSender }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                // 最新验证码极速识别卡片（系统蓝配色）
                if let otp = store.latestOTPItem, filterMode == .all || filterMode == .otp {
                    Section {
                        otpBannerCard(sender: otp.sender, code: otp.code, date: otp.date, conversationID: otp.conversationID)
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 8, trailing: 16))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                    }
                }

                // iOS 信息原生 3 列置顶对话网格：
                // 放在 Section header 中，避免 UICollectionViewCell 合并子视图的 contextMenu，确保每个置顶头像可独立长按取消置顶/已读/免打扰/删除！
                if !pinnedConversations.isEmpty {
                    Section {
                        EmptyView()
                    } header: {
                        pinnedGrid
                            .textCase(nil)
                            .padding(.top, 4)
                            .padding(.bottom, 10)
                    }
                }

                // 主会话列表
                Section {
                    if listConversations.isEmpty {
                        ContentUnavailableView(
                            filterMode == .unread ? "无未读信息" : "暂无信息",
                            systemImage: "message.fill",
                            description: Text("所有发往家中联通卡的短信都会通过 APNs 实时推送到这里。")
                        )
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    } else {
                        ForEach(listConversations) { conv in
                            let matchedImage = store.contact(matching: conv.phoneNumber)?.avatarImageData
                            Button {
                                openConversation(conv.id)
                            } label: {
                                ConversationRow(conversation: conv, avatarImageData: matchedImage)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .foregroundStyle(.primary)
                            .listRowInsets(EdgeInsets())
                            // 严格复刻参考图 1/3 原生滑动操作：左侧滑出系统蓝「标为已读/未读」
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    store.toggleUnreadConversation(conv.id)
                                } label: {
                                    Label(
                                        conv.unreadCount > 0 ? "标为已读" : "标为未读",
                                        systemImage: conv.unreadCount > 0 ? "message.fill" : "message.badge.filled.fill"
                                    )
                                }
                                .tint(.blue)
                            }
                            // 右侧滑出靛紫「免打扰」+ 红色「删除」
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    store.deleteConversation(conv.id)
                                } label: {
                                    Label("删除", systemImage: "trash.fill")
                                }

                                Button {
                                    store.toggleMuteConversation(conv.id)
                                } label: {
                                    Label(
                                        conv.isMuted ? "显示提醒" : "隐藏提醒",
                                        systemImage: conv.isMuted ? "bell.fill" : "bell.slash.fill"
                                    )
                                }
                                .tint(.indigo)
                            }
                            // 严格复刻参考图 3 长按呼出扩展菜单 + 对话气泡预览卡片（除 Ask Siri 外全部保留并实装）
                            .contextMenu {
                                conversationContextMenuItems(for: conv)
                            } preview: {
                                ConversationContextPreview(conversation: conv, avatarImageData: matchedImage)
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .navigationTitle(filterMode == .all ? "信息" : filterMode.rawValue)
            .navigationBarTitleDisplayMode(.large)
            // 父级视图统一管理底栏显隐，返回瞬间在 onAppear 零延迟恢复底栏
            .toolbar(tabBarVisibility, for: .tabBar)
            .onAppear {
                if tabBarVisibility != .visible {
                    tabBarVisibility = .visible
                }
            }
            .onChange(of: selectedConversationID) { _, newValue in
                tabBarVisibility = (newValue == nil) ? .visible : .hidden
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Section("筛选信息") {
                            ForEach(MessageFilterMode.allCases, id: \.self) { mode in
                                Button {
                                    withAnimation { filterMode = mode }
                                } label: {
                                    if filterMode == mode {
                                        Label(mode.rawValue, systemImage: "checkmark")
                                    } else {
                                        Text(mode.rawValue)
                                    }
                                }
                            }
                        }

                        Section("网关调试") {
                            Button {
                                store.simulateIncomingOTPSMS()
                            } label: {
                                Label("模拟收到新验证码", systemImage: "key.fill")
                            }
                            Button {
                                store.showingDeviceSheet = true
                            } label: {
                                Label("查看 U60 Pro 短信网关", systemImage: "antenna.radiowaves.left.and.right")
                            }
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease")
                            .foregroundStyle(filterMode == .all ? Color.primary : Color.blue)
                    }
                }

                // 光学微调 square.and.pencil 居中位置，避免在圆形液态玻璃按钮内视觉偏下
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingNewMessageSheet = true
                    } label: {
                        Image(systemName: "square.and.pencil")
                            .offset(y: -1)
                    }
                }
            }
            .navigationDestination(item: $selectedConversationID) { convID in
                ConversationDetailView(conversationID: convID)
            }
            .sheet(isPresented: $showingNewMessageSheet) {
                NewMessageSheet { openedID in
                    openConversation(openedID)
                }
            }
        }
    }

    @ViewBuilder
    private func conversationContextMenuItems(for conv: SMSConversation) -> some View {
        Section {
            Button {
                store.togglePinConversation(conv.id)
            } label: {
                Label(conv.isPinned ? "取消置顶" : "置顶", systemImage: conv.isPinned ? "pin.slash" : "pin")
            }

            Button {
                store.toggleUnreadConversation(conv.id)
            } label: {
                Label(
                    conv.unreadCount > 0 ? "标为已读" : "标为未读",
                    systemImage: conv.unreadCount > 0 ? "message" : "message.badge"
                )
            }

            Button {
                store.toggleMuteConversation(conv.id)
            } label: {
                Label(
                    conv.isMuted ? "显示提醒" : "隐藏提醒",
                    systemImage: conv.isMuted ? "bell" : "bell.slash"
                )
            }
        }

        Section {
            Button(role: .destructive) {
                store.deleteConversation(conv.id)
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }

    private func openConversation(_ id: UUID) {
        store.markConversationRead(id)
        tabBarVisibility = .hidden
        selectedConversationID = id
    }

    private func otpBannerCard(sender: String, code: String, date: Date, conversationID: UUID) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "key.radiowaves.forward.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.blue)
                .frame(width: 38, height: 38)
                .background(Color.blue.opacity(0.14), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("\(sender) · 验证码")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(NativeTimeFormatter.shortLabel(for: date))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                Text(code)
                    .font(.title3.weight(.bold).monospacedDigit())
                    .tracking(2)
                    .foregroundStyle(.primary)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                openConversation(conversationID)
            }

            Spacer()

            Button {
                store.copyVerificationCode(code, sender: sender)
            } label: {
                Label("复制", systemImage: "doc.on.doc")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.tint(.blue).interactive(), in: .capsule)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var pinnedGrid: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3),
            spacing: 16
        ) {
            ForEach(pinnedConversations) { conv in
                let matchedImage = store.contact(matching: conv.phoneNumber)?.avatarImageData
                PinnedConversationTile(
                    conversation: conv,
                    avatarImageData: matchedImage,
                    onTap: { openConversation(conv.id) },
                    onTogglePin: { store.togglePinConversation(conv.id) },
                    onToggleUnread: { store.toggleUnreadConversation(conv.id) },
                    onToggleMute: { store.toggleMuteConversation(conv.id) },
                    onDelete: { store.deleteConversation(conv.id) }
                )
                .id(conv.id)
            }
        }
    }
}

/// 独立置顶头像单元格：每个置顶联系人各自拥有独立 contextMenu 与聊天预览，按联系人精准操作
private struct PinnedConversationTile: View {
    let conversation: SMSConversation
    let avatarImageData: Data?
    let onTap: () -> Void
    let onTogglePin: () -> Void
    let onToggleUnread: () -> Void
    let onToggleMute: () -> Void
    let onDelete: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 7) {
                ZStack(alignment: .topTrailing) {
                    ContactAvatarView(
                        initials: conversation.avatarInitials,
                        symbol: conversation.avatarSymbol,
                        imageData: avatarImageData,
                        style: conversation.avatarHue,
                        size: 76
                    )

                    if conversation.unreadCount > 0 {
                        Circle()
                            .fill(Color.blue)
                            .frame(width: 15, height: 15)
                            .overlay(
                                Circle()
                                    .stroke(Color(uiColor: .systemBackground), lineWidth: 2.5)
                            )
                            .offset(x: 2, y: 2)
                    }
                }

                Text(conversation.senderName)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            .padding(6)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Section {
                Button(action: onTogglePin) {
                    Label("取消置顶", systemImage: "pin.slash")
                }
                Button(action: onToggleUnread) {
                    Label(
                        conversation.unreadCount > 0 ? "标为已读" : "标为未读",
                        systemImage: conversation.unreadCount > 0 ? "message" : "message.badge"
                    )
                }
                Button(action: onToggleMute) {
                    Label(
                        conversation.isMuted ? "显示提醒" : "隐藏提醒",
                        systemImage: conversation.isMuted ? "bell" : "bell.slash"
                    )
                }
            }
            Section {
                Button(role: .destructive, action: onDelete) {
                    Label("删除", systemImage: "trash")
                }
            }
        } preview: {
            ConversationContextPreview(conversation: conversation, avatarImageData: avatarImageData)
        }
    }
}

/// 严格按实测像素还原未读蓝点间距与比例：
/// 左边距 8pt -> 蓝点 10pt -> 间距 8pt -> 头像 45pt (左缘 26pt) -> 间距 12pt -> 文字 (左缘 83pt)
private struct ConversationRow: View {
    let conversation: SMSConversation
    let avatarImageData: Data?

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Circle()
                .fill(conversation.unreadCount > 0 ? Color.blue : Color.clear)
                .frame(width: 10, height: 10)
                .padding(.leading, 8)
                .padding(.trailing, 8)

            ContactAvatarView(
                initials: conversation.avatarInitials,
                symbol: conversation.avatarSymbol,
                imageData: avatarImageData,
                style: conversation.avatarHue,
                size: 45,
                roundedSquare: avatarImageData != nil
            )
            .padding(.trailing, 12)

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(conversation.senderName)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    HStack(spacing: 4) {
                        if let date = conversation.lastMessage?.date {
                            Text(NativeTimeFormatter.shortLabel(for: date))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }

                HStack(alignment: .top, spacing: 6) {
                    Text(conversation.lastMessage?.text ?? "暂无消息")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)

                    Spacer(minLength: 4)

                    if conversation.isMuted {
                        Image(systemName: "bell.slash.fill")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .alignmentGuide(.listRowSeparatorLeading) { dimensions in
                dimensions[.leading]
            }
        }
        .padding(.trailing, 16)
        .padding(.vertical, 10)
    }
}

/// 长按信息会话时弹出的原生对话气泡预览卡片
private struct ConversationContextPreview: View {
    let conversation: SMSConversation
    let avatarImageData: Data?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ContactAvatarView(
                    initials: conversation.avatarInitials,
                    symbol: conversation.avatarSymbol,
                    imageData: avatarImageData,
                    style: conversation.avatarHue,
                    size: 32,
                    roundedSquare: avatarImageData != nil
                )
                VStack(alignment: .leading, spacing: 1) {
                    Text(conversation.senderName)
                        .font(.subheadline.weight(.semibold))
                    Text(conversation.phoneNumber)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let date = conversation.lastMessage?.date {
                    Text(NativeTimeFormatter.shortLabel(for: date))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                ForEach(conversation.messages.suffix(2)) { msg in
                    HStack {
                        if msg.isFromMe { Spacer(minLength: 32) }
                        Text(msg.text)
                            .font(.subheadline)
                            .foregroundStyle(msg.isFromMe ? .white : .primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                msg.isFromMe
                                    ? Color(red: 0.18, green: 0.82, blue: 0.35)
                                    : Color(uiColor: .secondarySystemFill),
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                            )
                        if !msg.isFromMe { Spacer(minLength: 32) }
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 320, alignment: .leading)
        .background(Color(uiColor: .systemBackground))
    }
}
