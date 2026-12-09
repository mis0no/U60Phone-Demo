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
                // 最新验证码极速识别卡片
                if let otp = store.latestOTPItem, filterMode == .all || filterMode == .otp {
                    Section {
                        otpBannerCard(sender: otp.sender, code: otp.code, date: otp.date, conversationID: otp.conversationID)
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 8, trailing: 16))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                    }
                }

                // iOS 信息原生 3 列置顶对话网格
                if !pinnedConversations.isEmpty {
                    Section {
                        pinnedGrid
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 12, trailing: 16))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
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
                            Button {
                                openConversation(conv.id)
                            } label: {
                                ConversationRow(conversation: conv)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .foregroundStyle(.primary)
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                    Button {
                                        store.togglePinConversation(conv.id)
                                    } label: {
                                        Label(conv.isPinned ? "取消置顶" : "置顶", systemImage: conv.isPinned ? "pin.slash.fill" : "pin.fill")
                                    }
                                    .tint(.yellow)
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        store.deleteConversation(conv.id)
                                    } label: {
                                        Label("删除", systemImage: "trash.fill")
                                    }

                                    Button {
                                        store.toggleMuteConversation(conv.id)
                                    } label: {
                                        Label(conv.isMuted ? "取消静音" : "隐藏提醒", systemImage: conv.isMuted ? "bell.fill" : "bell.slash.fill")
                                    }
                                    .tint(.indigo)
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
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingNewMessageSheet = true
                    } label: {
                        Image(systemName: "square.and.pencil")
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

    private func openConversation(_ id: UUID) {
        store.markConversationRead(id)
        tabBarVisibility = .hidden
        selectedConversationID = id
    }

    private func otpBannerCard(sender: String, code: String, date: Date, conversationID: UUID) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "key.radiowaves.forward.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.green)
                .frame(width: 38, height: 38)
                .background(Color.green.opacity(0.14), in: Circle())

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
            .glassEffect(.regular.tint(.green).interactive(), in: .capsule)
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
                Button {
                    openConversation(conv.id)
                } label: {
                    VStack(spacing: 7) {
                        ZStack(alignment: .topTrailing) {
                            ContactAvatarView(
                                initials: conv.avatarInitials,
                                symbol: conv.avatarSymbol,
                                style: conv.avatarHue,
                                size: 78
                            )

                            if conv.unreadCount > 0 {
                                Circle()
                                    .fill(Color.blue)
                                    .frame(width: 16, height: 16)
                                    .overlay(
                                        Circle()
                                            .stroke(Color(uiColor: .systemBackground), lineWidth: 2.5)
                                    )
                                    .offset(x: 2, y: 2)
                            }
                        }

                        Text(conv.senderName)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button {
                        store.togglePinConversation(conv.id)
                    } label: {
                        Label("取消置顶", systemImage: "pin.slash")
                    }
                }
            }
        }
    }
}

private struct ConversationRow: View {
    let conversation: SMSConversation

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Circle()
                .fill(conversation.unreadCount > 0 ? Color.blue : Color.clear)
                .frame(width: 10, height: 10)

            ContactAvatarView(
                initials: conversation.avatarInitials,
                symbol: conversation.avatarSymbol,
                style: conversation.avatarHue,
                size: 48
            )

            VStack(alignment: .leading, spacing: 4) {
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
        }
        .padding(.vertical, 4)
    }
}
