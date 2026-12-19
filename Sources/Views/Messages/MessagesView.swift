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
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var navPath: [UUID] = []
    @State private var splitSelectedConvID: UUID?
    @State private var filterMode: MessageFilterMode = .all
    @State private var showingNewMessageSheet = false
    @State private var tabBarVisibility: Visibility = .visible
    @State private var isSelecting = false
    @State private var selectedIDs: Set<UUID> = []
    @State private var showingBatchDeleteConfirm = false

    private var isSplitMode: Bool {
        horizontalSizeClass == .regular
    }

    private var activeSplitConversationID: UUID? {
        if let id = splitSelectedConvID,
           store.conversations.contains(where: { $0.id == id }) {
            return id
        }
        return store.conversations.first?.id
    }

    private var pinnedConversations: [SMSConversation] {
        guard filterMode == .all, !isSelecting else { return [] }
        return store.conversations.filter(\.isPinned)
    }

    private var listConversations: [SMSConversation] {
        switch filterMode {
        case .all:
            return isSelecting ? store.conversations : store.conversations.filter { !$0.isPinned }
        case .otp:
            return store.conversations.filter { $0.latestVerificationCode != nil }
        case .unread:
            return store.conversations.filter { $0.unreadCount > 0 }
        case .known:
            return store.conversations.filter { !$0.isServiceSender }
        }
    }

    private var hasAnySelectedUnread: Bool {
        store.conversations.contains { selectedIDs.contains($0.id) && $0.unreadCount > 0 }
    }

    var body: some View {
        Group {
            if isSplitMode {
                // iPhone Duo 展开态原生双栏分屏（复刻官方示例图 1：左会话列表蓝胶囊高亮 + 右对话页左上角紧凑胶囊）
                NavigationSplitView(columnVisibility: .constant(.all)) {
                    messagesListCore
                        .navigationSplitViewColumnWidth(min: 300, ideal: 340, max: 390)
                } detail: {
                    if let activeID = activeSplitConversationID {
                        NavigationStack {
                            ConversationDetailView(conversationID: activeID, isInSplitView: true)
                        }
                        .id(activeID)
                    } else {
                        ContentUnavailableView(
                            "未选择对话",
                            systemImage: "message.fill",
                            description: Text("从左侧列表选择任意会话开始查看或回复短信。")
                        )
                    }
                }
                .navigationSplitViewStyle(.balanced)
            } else {
                NavigationStack(path: $navPath) {
                    messagesListCore
                        .navigationDestination(for: UUID.self) { convID in
                            ConversationDetailView(conversationID: convID)
                        }
                }
            }
        }
        .onChange(of: horizontalSizeClass) { _, newClass in
            if newClass == .regular {
                if let pushedID = navPath.last {
                    splitSelectedConvID = pushedID
                    navPath.removeAll()
                } else if splitSelectedConvID == nil {
                    splitSelectedConvID = store.conversations.first?.id
                }
                if !isSelecting {
                    tabBarVisibility = .visible
                }
            }
        }
        .sheet(isPresented: $showingNewMessageSheet) {
            NewMessageSheet { openedID in
                openConversation(openedID)
            }
        }
    }

    private var messagesListCore: some View {
        List {
            // 最新验证码极速识别卡片（系统蓝配色；多选模式下隐藏保持列表整洁）
            if !isSelecting, let otp = store.latestOTPItem, filterMode == .all || filterMode == .otp {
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
                        let isSplitHighlighted = isSplitMode && !isSelecting && activeSplitConversationID == conv.id
                        let isNavHighlighted = !isSplitMode && !isSelecting && navPath.last == conv.id
                        let isMultiSelected = isSelecting && selectedIDs.contains(conv.id)

                        Group {
                            if isSelecting {
                                Button {
                                    toggleSelection(conv.id)
                                } label: {
                                    ConversationRow(
                                        conversation: conv,
                                        matchedContact: matchedContact,
                                        isSelecting: true,
                                        isSelected: isMultiSelected,
                                        isSplitSelected: false
                                    )
                                }
                                .buttonStyle(.plain)
                            } else if isSplitMode {
                                Button {
                                    openConversation(conv.id)
                                } label: {
                                    ConversationRow(
                                        conversation: conv,
                                        matchedContact: matchedContact,
                                        isSelecting: false,
                                        isSelected: false,
                                        isSplitSelected: isSplitHighlighted
                                    )
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    conversationContextMenu(for: conv)
                                } preview: {
                                    PureChatBubblePreview(conversation: conv)
                                        .frame(width: 344, height: 370)
                                }
                            } else {
                                NavigationLink(value: conv.id) {
                                    ConversationRow(
                                        conversation: conv,
                                        matchedContact: matchedContact,
                                        isSelecting: false,
                                        isSelected: false,
                                        isSplitSelected: false
                                    )
                                }
                                .navigationLinkIndicatorVisibility(.hidden)
                                .contextMenu {
                                    conversationContextMenu(for: conv)
                                } preview: {
                                    PureChatBubblePreview(conversation: conv)
                                        .frame(width: 344, height: 370)
                                }
                            }
                        }
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(isSplitHighlighted ? .hidden : .visible, edges: .bottom)
                        .listRowBackground(
                            Group {
                                if isSplitHighlighted {
                                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                                        .fill(Color.blue)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 2)
                                } else if isMultiSelected {
                                    Color(uiColor: .secondarySystemFill)
                                } else if isNavHighlighted {
                                    Color(uiColor: .systemFill)
                                } else {
                                    Color.clear
                                }
                            }
                        )
                        .animation(.easeOut(duration: 0.20), value: isNavHighlighted)
                        .animation(.easeOut(duration: 0.18), value: isSplitHighlighted)
                        .animation(.easeOut(duration: 0.16), value: isMultiSelected)
                            // 左侧滑出系统蓝「标为已读/未读」（多选模式下禁用侧滑）
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                if !isSelecting {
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
                            }
                            // 右侧滑出靛紫「免打扰」+ 红色「删除」
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                if !isSelecting {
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
            .safeAreaInset(edge: .bottom) {
                if isSelecting {
                    selectionBottomBar
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .onAppear {
                if splitSelectedConvID == nil {
                    splitSelectedConvID = store.conversations.first?.id
                }
                if let pendingID = store.pendingConversationIDToOpen {
                    store.pendingConversationIDToOpen = nil
                    if isSelecting { exitSelectionMode() }
                    filterMode = .all
                    openConversation(pendingID, replaceStack: true)
                } else if (isSplitMode || navPath.isEmpty) && !isSelecting && tabBarVisibility != .visible {
                    tabBarVisibility = .visible
                }
            }
            .onChange(of: store.pendingConversationIDToOpen) { _, pendingID in
                guard let pendingID else { return }
                store.pendingConversationIDToOpen = nil
                if isSelecting { exitSelectionMode() }
                filterMode = .all
                openConversation(pendingID, replaceStack: true)
            }
            .onChange(of: navPath) { _, newPath in
                if let activeID = newPath.last {
                    store.markConversationRead(activeID)
                    if !isSplitMode { tabBarVisibility = .hidden }
                } else if !isSelecting {
                    tabBarVisibility = .visible
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if isSelecting {
                        // 严格复刻系统原生多选模式左上角蓝色圆形 ✓ 完成按钮
                        Button {
                            exitSelectionMode()
                        } label: {
                            Image(systemName: "checkmark")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.blue)
                        .accessibilityLabel("完成")
                    } else {
                        Menu {
                            Section {
                                Button {
                                    enterSelectionMode()
                                } label: {
                                    Label("选择", systemImage: "checkmark.circle")
                                }
                            }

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
                }

                if !isSelecting {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showingNewMessageSheet = true
                        } label: {
                            Image(systemName: "square.and.pencil")
                                .offset(y: -1)
                        }
                    }
                }
            }
            .confirmationDialog(
                "删除选中的 \(selectedIDs.count) 个对话？",
                isPresented: $showingBatchDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("删除", role: .destructive) {
                    store.deleteConversations(selectedIDs)
                    exitSelectionMode()
                }
                Button("取消", role: .cancel) {}
            }
    }

    @ViewBuilder
    private func conversationContextMenu(for conv: SMSConversation) -> some View {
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
    }

    /// 严格复刻系统原生信息多选底栏：左悬浮「已读 / 未读 / 全部已读」液态玻璃胶囊 + 右悬浮圆形垃圾桶液态玻璃按钮
    private var selectionBottomBar: some View {
        let leftTitle: String = {
            if selectedIDs.isEmpty {
                return "全部已读"
            }
            return hasAnySelectedUnread ? "已读" : "未读"
        }()

        let leftEnabled: Bool = selectedIDs.isEmpty ? (store.totalUnreadMessages > 0) : true

        return GlassEffectContainer(spacing: 16) {
            HStack {
                Button {
                    if selectedIDs.isEmpty {
                        store.markAllConversationsRead()
                    } else if hasAnySelectedUnread {
                        store.markConversationsRead(selectedIDs)
                    } else {
                        store.markConversationsUnread(selectedIDs)
                    }
                    exitSelectionMode()
                } label: {
                    Text(leftTitle)
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(leftEnabled ? Color.primary : Color.secondary.opacity(0.45))
                        .padding(.horizontal, 20)
                        .frame(height: 48)
                }
                .buttonStyle(.plain)
                .disabled(!leftEnabled)
                .glassEffect(.regular.interactive(), in: .capsule)

                Spacer()

                Button {
                    showingBatchDeleteConfirm = true
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(selectedIDs.isEmpty ? Color.secondary.opacity(0.45) : Color.primary)
                        .frame(width: 48, height: 48)
                }
                .buttonStyle(.plain)
                .disabled(selectedIDs.isEmpty)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("删除所选对话")
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 10)
        }
    }

    private func enterSelectionMode() {
        Haptics.light()
        selectedIDs.removeAll()
        withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
            isSelecting = true
            tabBarVisibility = .hidden
        }
    }

    private func exitSelectionMode() {
        Haptics.light()
        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
            isSelecting = false
            selectedIDs.removeAll()
            if navPath.isEmpty {
                tabBarVisibility = .visible
            }
        }
    }

    private func toggleSelection(_ id: UUID) {
        Haptics.light()
        if selectedIDs.contains(id) {
            selectedIDs.remove(id)
        } else {
            selectedIDs.insert(id)
        }
    }

    private func openConversation(_ id: UUID, replaceStack: Bool = false) {
        store.markConversationRead(id)
        if isSplitMode {
            splitSelectedConvID = id
            if !isSelecting { tabBarVisibility = .visible }
        } else {
            tabBarVisibility = .hidden
            if replaceStack {
                navPath = [id]
            } else if navPath.last != id {
                navPath.append(id)
            }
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
    var isSelecting: Bool = false
    var isSelected: Bool = false
    var isSplitSelected: Bool = false

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            if isSelecting {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 23, weight: .regular))
                    .foregroundStyle(isSelected ? Color.blue : Color.secondary.opacity(0.45))
                    .frame(width: 24, height: 24)
                    .padding(.leading, 16)
                    .padding(.trailing, 14)
            } else {
                Circle()
                    .fill(conversation.unreadCount > 0 ? (isSplitSelected ? Color.white : Color.blue) : Color.clear)
                    .frame(width: 10, height: 10)
                    .padding(.leading, 8)
                    .padding(.trailing, 8)
            }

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
                        .foregroundStyle(isSplitSelected ? Color.white : Color.primary)
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    HStack(spacing: 4) {
                        if let date = conversation.lastMessage?.date {
                            Text(NativeTimeFormatter.shortLabel(for: date))
                                .font(.subheadline)
                                .foregroundStyle(isSplitSelected ? Color.white.opacity(0.85) : Color.secondary)
                        }
                        if !isSelecting && !isSplitSelected {
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }

                HStack(alignment: .top, spacing: 6) {
                    Text(conversation.lastMessage?.text ?? "暂无消息")
                        .font(.subheadline)
                        .foregroundStyle(isSplitSelected ? Color.white.opacity(0.88) : Color.secondary)
                        .lineLimit(2, reservesSpace: true)

                    Spacer(minLength: 4)

                    if conversation.isMuted {
                        Image(systemName: "bell.slash.fill")
                            .font(.caption)
                            .foregroundStyle(isSplitSelected ? Color.white.opacity(0.80) : Color.secondary)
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
        .contentShape(Rectangle())
    }
}
