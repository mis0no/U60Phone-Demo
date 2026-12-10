import SwiftUI
import UIKit

enum MessageFilterMode: String, CaseIterable {
    case all = "所有信息"
    case otp = "验证码"
    case unread = "未读信息"
    case known = "已知联系人"
}

struct MessagesView: View {
    @Environment(AppStore.self) private var store
    @State private var navPath: [UUID] = []
    @State private var filterMode: MessageFilterMode = .all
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
        NavigationStack(path: $navPath) {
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
                // 每个置顶头像挂载独立的原生 UIKit UIContextMenuInteraction，100% 独立长按预览，
                // 且点击预览对话窗通过 willPerformPreviewActionForMenuWith 原生展开全屏对话页！
                if !pinnedConversations.isEmpty {
                    Section {
                        pinnedGrid
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 12, trailing: 16))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                    }
                }

                // 主会话列表：完全对齐通讯录页体验——使用原生 NavigationLink(value:) + 绑定 navPath 选中高亮，
                // 进入/退出二级对话页面的点击反馈与通讯录 100% 一致！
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
                            let matchedContact = store.contact(matching: conv.phoneNumber)
                            let isRowSelected = navPath.last == conv.id
                            NavigationLink(value: conv.id) {
                                ConversationRow(conversation: conv, matchedContact: matchedContact)
                            }
                            .navigationLinkIndicatorVisibility(.hidden)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(isRowSelected ? Color(uiColor: .systemFill) : Color.clear)
                            .animation(.easeOut(duration: 0.28), value: isRowSelected)
                            // 左侧滑出系统蓝「标为已读/未读」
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
                            // 长按呼出纯净气泡对话窗 + 4 项扩展菜单（去 Ask Siri）
                            .contextMenu {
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

                                Button(role: .destructive) {
                                    store.deleteConversation(conv.id)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            } preview: {
                                PureChatBubblePreview(conversation: conv)
                                    .frame(width: 344, height: 370)
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .navigationLinkIndicatorVisibility(.hidden)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .navigationTitle(filterMode == .all ? "信息" : filterMode.rawValue)
            .navigationBarTitleDisplayMode(.large)
            .toolbar(tabBarVisibility, for: .tabBar)
            .onAppear {
                if let pendingID = store.pendingConversationIDToOpen {
                    store.pendingConversationIDToOpen = nil
                    filterMode = .all
                    store.markConversationRead(pendingID)
                    tabBarVisibility = .hidden
                    navPath = [pendingID]
                } else if navPath.isEmpty && tabBarVisibility != .visible {
                    tabBarVisibility = .visible
                }
            }
            .onChange(of: store.pendingConversationIDToOpen) { _, pendingID in
                guard let pendingID else { return }
                store.pendingConversationIDToOpen = nil
                filterMode = .all
                store.markConversationRead(pendingID)
                tabBarVisibility = .hidden
                navPath = [pendingID]
            }
            .onChange(of: navPath) { _, newPath in
                if let activeID = newPath.last {
                    store.markConversationRead(activeID)
                    tabBarVisibility = .hidden
                } else {
                    tabBarVisibility = .visible
                }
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

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingNewMessageSheet = true
                    } label: {
                        Image(systemName: "square.and.pencil")
                            .offset(y: -1)
                    }
                }
            }
            .navigationDestination(for: UUID.self) { convID in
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
        if navPath.last != id {
            navPath.append(id)
        }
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
                let matchedContact = store.contact(matching: conv.phoneNumber)
                VStack(spacing: 7) {
                    ZStack(alignment: .topTrailing) {
                        // 100% 同步统一联系人头像规则（通讯录联系人用原图/扁平灰紫+姓氏或首字母，陌生号码用原生剪影）
                        if let matchedContact {
                            ContactAvatarView(contact: matchedContact, size: 76, forceCircle: true)
                        } else if conv.isServiceSender {
                            ContactAvatarView(
                                initials: conv.avatarInitials,
                                symbol: conv.avatarSymbol,
                                imageData: nil,
                                style: conv.avatarHue,
                                size: 76
                            )
                        } else {
                            ContactAvatarView(initials: "", size: 76, isUnknownCaller: true)
                        }

                        if conv.unreadCount > 0 {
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

                    Text(conv.senderName)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity)
                .overlay {
                    NativeConversationPeekOverlay(
                        conversation: conv,
                        isSelected: navPath.last == conv.id,
                        highlightCornerRadius: 18,
                        onTap: { openConversation(conv.id) },
                        onCommitPreview: { openConversation(conv.id) },
                        onTogglePin: { store.togglePinConversation(conv.id) },
                        onToggleUnread: { store.toggleUnreadConversation(conv.id) },
                        onToggleMute: { store.toggleMuteConversation(conv.id) },
                        onDelete: { store.deleteConversation(conv.id) }
                    )
                }
                .id(conv.id)
            }
        }
    }
}

/// 置顶头像专用原生 UIKit UIContextMenuInteraction 层（独立长按 + 点击对话预览窗直接展开全屏对话）
private struct NativeConversationPeekOverlay: UIViewRepresentable {
    let conversation: SMSConversation
    let isSelected: Bool
    let highlightCornerRadius: CGFloat
    let onTap: () -> Void
    let onCommitPreview: () -> Void
    let onTogglePin: () -> Void
    let onToggleUnread: () -> Void
    let onToggleMute: () -> Void
    let onDelete: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> PeekInteractiveView {
        let view = PeekInteractiveView()
        view.backgroundColor = .clear
        view.highlightCornerRadius = highlightCornerRadius
        view.updateSelectedState(isSelected, animated: false)
        view.onTap = {
            context.coordinator.parent.onTap()
        }

        let interaction = UIContextMenuInteraction(delegate: context.coordinator)
        view.addInteraction(interaction)
        return view
    }

    func updateUIView(_ uiView: PeekInteractiveView, context: Context) {
        context.coordinator.parent = self
        uiView.highlightCornerRadius = highlightCornerRadius
        uiView.updateSelectedState(isSelected, animated: true)
        uiView.onTap = {
            context.coordinator.parent.onTap()
        }
    }

    final class PeekInteractiveView: UIView {
        var onTap: (() -> Void)?
        var highlightCornerRadius: CGFloat = 18 {
            didSet {
                highlightLayer.layer.cornerRadius = highlightCornerRadius
            }
        }

        private let highlightLayer = UIView()
        private var isPersistedSelected = false

        override init(frame: CGRect) {
            super.init(frame: frame)
            highlightLayer.backgroundColor = UIColor.systemFill
            highlightLayer.alpha = 0
            highlightLayer.isUserInteractionEnabled = false
            highlightLayer.clipsToBounds = true
            addSubview(highlightLayer)

            let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
            tap.cancelsTouchesInView = false
            addGestureRecognizer(tap)
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            highlightLayer.frame = bounds
            highlightLayer.layer.cornerRadius = highlightCornerRadius
        }

        func updateSelectedState(_ selected: Bool, animated: Bool) {
            let wasSelected = isPersistedSelected
            isPersistedSelected = selected
            if selected {
                highlightLayer.alpha = 1
            } else if wasSelected {
                if animated {
                    UIView.animate(withDuration: 0.28, delay: 0.04, options: .curveEaseOut) {
                        self.highlightLayer.alpha = 0
                    }
                } else {
                    highlightLayer.alpha = 0
                }
            }
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesBegan(touches, with: event)
            highlightLayer.alpha = 1
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesEnded(touches, with: event)
            guard !isPersistedSelected else { return }
            UIView.animate(withDuration: 0.18) {
                if !self.isPersistedSelected {
                    self.highlightLayer.alpha = 0
                }
            }
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesCancelled(touches, with: event)
            guard !isPersistedSelected else { return }
            UIView.animate(withDuration: 0.14) {
                if !self.isPersistedSelected {
                    self.highlightLayer.alpha = 0
                }
            }
        }

        @objc private func handleTap() {
            isPersistedSelected = true
            highlightLayer.alpha = 1
            onTap?()
        }
    }

    final class Coordinator: NSObject, UIContextMenuInteractionDelegate {
        var parent: NativeConversationPeekOverlay

        init(parent: NativeConversationPeekOverlay) {
            self.parent = parent
        }

        func contextMenuInteraction(
            _ interaction: UIContextMenuInteraction,
            configurationForMenuAtLocation location: CGPoint
        ) -> UIContextMenuConfiguration? {
            let conv = parent.conversation
            return UIContextMenuConfiguration(
                identifier: conv.id as NSUUID,
                previewProvider: {
                    let previewView = PureChatBubblePreview(conversation: conv)
                    let host = UIHostingController(rootView: previewView)
                    host.view.backgroundColor = .clear
                    host.preferredContentSize = CGSize(width: 344, height: 370)
                    return host
                },
                actionProvider: { [weak self] _ in
                    guard let self else { return nil }
                    let current = self.parent.conversation

                    let pinAction = UIAction(
                        title: current.isPinned ? "取消置顶" : "置顶",
                        image: UIImage(systemName: current.isPinned ? "pin.slash" : "pin")
                    ) { _ in
                        self.parent.onTogglePin()
                    }

                    let readAction = UIAction(
                        title: current.unreadCount > 0 ? "标为已读" : "标为未读",
                        image: UIImage(systemName: current.unreadCount > 0 ? "message" : "message.badge")
                    ) { _ in
                        self.parent.onToggleUnread()
                    }

                    let muteAction = UIAction(
                        title: current.isMuted ? "显示提醒" : "隐藏提醒",
                        image: UIImage(systemName: current.isMuted ? "bell" : "bell.slash")
                    ) { _ in
                        self.parent.onToggleMute()
                    }

                    let deleteAction = UIAction(
                        title: "删除",
                        image: UIImage(systemName: "trash"),
                        attributes: .destructive
                    ) { _ in
                        self.parent.onDelete()
                    }

                    return UIMenu(title: "", children: [pinAction, readAction, muteAction, deleteAction])
                }
            )
        }

        func contextMenuInteraction(
            _ interaction: UIContextMenuInteraction,
            willPerformPreviewActionForMenuWith configuration: UIContextMenuConfiguration,
            animator: UIContextMenuInteractionCommitAnimating
        ) {
            animator.preferredCommitStyle = .pop
            animator.addCompletion { [weak self] in
                self?.parent.onCommitPreview()
            }
        }
    }
}

/// 严格复刻参考图：无多余顶部栏，直接展示纯净真实气泡与时间轴的对话预览窗
private struct PureChatBubblePreview: View {
    let conversation: SMSConversation
    private let iosSMSGreen = Color(red: 0.18, green: 0.82, blue: 0.35)

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 10) {
                let recent = Array(conversation.messages.suffix(4))
                ForEach(Array(recent.enumerated()), id: \.element.id) { idx, msg in
                    if idx == 0 || (idx > 0 && msg.date.timeIntervalSince(recent[idx - 1].date) > 1800) {
                        Text(NativeTimeFormatter.shortLabel(for: msg.date))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                            .padding(.top, idx == 0 ? 4 : 6)
                    }

                    HStack {
                        if msg.isFromMe { Spacer(minLength: 42) }

                        Text(msg.text)
                            .font(.subheadline)
                            .foregroundStyle(msg.isFromMe ? .white : .primary)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 9)
                            .padding(msg.isFromMe ? .trailing : .leading, 5)
                            .background(
                                MessageBubbleShape(isFromMe: msg.isFromMe, showsTail: true)
                                    .fill(msg.isFromMe ? iosSMSGreen : Color(uiColor: .secondarySystemFill))
                            )

                        if !msg.isFromMe { Spacer(minLength: 42) }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
    }
}

/// 严格按实测像素还原未读蓝点间距与比例：
/// 左边距 8pt -> 蓝点 10pt -> 间距 8pt -> 头像 45pt (左缘 26pt) -> 间距 12pt -> 文字 (左缘 83pt)
private struct ConversationRow: View {
    let conversation: SMSConversation
    let matchedContact: PhoneContact?

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Circle()
                .fill(conversation.unreadCount > 0 ? Color.blue : Color.clear)
                .frame(width: 10, height: 10)
                .padding(.leading, 8)
                .padding(.trailing, 8)

            Group {
                if let matchedContact {
                    ContactAvatarView(contact: matchedContact, size: 45)
                } else if conversation.isServiceSender {
                    ContactAvatarView(
                        initials: conversation.avatarInitials,
                        symbol: conversation.avatarSymbol,
                        size: 45
                    )
                } else {
                    ContactAvatarView(initials: "", size: 45, isUnknownCaller: true)
                }
            }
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
                        .lineLimit(2, reservesSpace: true)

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
        .frame(minHeight: 86, alignment: .center)
    }
}
