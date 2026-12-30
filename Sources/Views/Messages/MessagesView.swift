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
    @State private var filterMode: MessageFilterMode = .all
    @State private var showingNewMessageSheet = false
    @State private var isSelecting = false
    @State private var selectedIDs: Set<UUID> = []
    @State private var showingBatchDeleteConfirm = false
    @State private var isCurrentlyRegularSplit = false
    @State private var isCurrentlyLandscape = false
    @State private var splitColumnVisibility: NavigationSplitViewVisibility = .automatic

    /// 兼顾直板机、折叠态、展开竖屏（沿着长边拿起，单栏一屏一级）与展开横屏（双栏）四态：
    private func resolvedTabBarVisibility(isSplitMode: Bool) -> Visibility {
        if isSplitMode {
            return .automatic
        }
        return (navPath.isEmpty && !isSelecting) ? .visible : .hidden
    }

    private var activeSplitConversationID: UUID? {
        if let id = store.selectedConversationID,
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
        GeometryReader { rootGeo in
            // 使用真实 UIWindow 宽高判断横竖屏（避免竖屏弹起软键盘导致 rootGeo.size.height 缩小）
            let fullW = rootGeo.size.width + rootGeo.safeAreaInsets.leading + rootGeo.safeAreaInsets.trailing
            let fullH = rootGeo.size.height + rootGeo.safeAreaInsets.top + rootGeo.safeAreaInsets.bottom
            let windowBounds: CGRect? = {
                let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
                return (scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first)?.bounds
            }()
            let isLandscapeOrientation = windowBounds.map { $0.width > $0.height } ?? (fullW > fullH)
            // iPhone Duo 展开态（横屏 & 竖屏均属 horizontalSizeClass == .regular）：
            // 严格使用系统原生 NavigationSplitView：
            // - 展开竖屏：默认全屏展示消息对话页，左上角原生 sidebar.left 按钮一键呼出毛玻璃侧栏抽屉；
            // - 展开横屏：左右双栏常驻（左 ~39% 列表，右对话窗），右上角「筛选 ≡」+「编辑」并排；
            // 折叠外屏 & 直板机 iPhone 18 Pro（compact）：保持原 NavigationStack 零改动！
            let isRegularSplit = (horizontalSizeClass == .regular)

            Group {
                if isRegularSplit {
                    NavigationSplitView(columnVisibility: $splitColumnVisibility) {
                        messagesListContent(isSplitMode: true)
                            .navigationSplitViewColumnWidth(min: 300, ideal: 365, max: 390)
                    } detail: {
                        if let activeID = activeSplitConversationID {
                            ConversationDetailView(conversationID: activeID, isSplitDetailPane: true)
                                .id(activeID)
                        } else {
                            ContentUnavailableView(
                                "未选择对话",
                                systemImage: "message.fill",
                                description: Text("从左侧列表选择任意会话开始查看或回复短信。")
                            )
                        }
                    }
                    .navigationSplitViewStyle(.automatic)
                } else {
                    NavigationStack(path: $navPath) {
                        messagesListContent(isSplitMode: false)
                            .navigationDestination(for: UUID.self) { conversationID in
                                ConversationDetailView(conversationID: conversationID, isSplitDetailPane: false)
                            }
                    }
                }
            }
            .onAppear {
                isCurrentlyRegularSplit = isRegularSplit
                isCurrentlyLandscape = isLandscapeOrientation
                if isRegularSplit {
                    if store.selectedConversationID == nil {
                        store.selectedConversationID = store.conversations.first?.id
                    }
                    splitColumnVisibility = isLandscapeOrientation ? .all : .detailOnly
                }
                if let pendingID = store.pendingConversationIDToOpen {
                    store.pendingConversationIDToOpen = nil
                    if isSelecting { exitSelectionMode() }
                    filterMode = .all
                    openConversation(pendingID, inSplitMode: isRegularSplit)
                }
            }
            .onChange(of: isRegularSplit) { _, nowRegular in
                isCurrentlyRegularSplit = nowRegular
                if nowRegular {
                    if store.selectedConversationID == nil {
                        store.selectedConversationID = store.conversations.first?.id
                    }
                    splitColumnVisibility = isLandscapeOrientation ? .all : .detailOnly
                }
            }
            .onChange(of: isLandscapeOrientation) { _, nowLandscape in
                isCurrentlyLandscape = nowLandscape
                if isRegularSplit {
                    splitColumnVisibility = nowLandscape ? .all : .detailOnly
                }
            }
        }
        .onChange(of: store.pendingConversationIDToOpen) { _, pendingID in
            guard let pendingID else { return }
            store.pendingConversationIDToOpen = nil
            if isSelecting { exitSelectionMode() }
            filterMode = .all
            openConversation(pendingID, inSplitMode: isCurrentlyRegularSplit)
        }
        .onChange(of: navPath) { _, newPath in
            if let lastID = newPath.last {
                store.selectedConversationID = lastID
            }
        }
        .sheet(isPresented: $showingNewMessageSheet) {
            NewMessageSheet { openedID in
                openConversation(openedID, inSplitMode: isCurrentlyRegularSplit)
            }
        }
    }

    @ViewBuilder
    private func messagesListContent(isSplitMode: Bool) -> some View {
        List {
            // 最新验证码极速识别卡片（多选模式下隐藏保持列表整洁）
            if !isSelecting, let otp = store.latestOTPItem, filterMode == .all || filterMode == .otp {
                Section {
                    otpBannerCard(sender: otp.sender, code: otp.code, date: otp.date, conversationID: otp.conversationID, isSplitMode: isSplitMode)
                        .listRowInsets(EdgeInsets(top: 6, leading: isSplitMode ? 12 : 16, bottom: 8, trailing: isSplitMode ? 12 : 16))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }
            }

            // iOS 信息原生 3 列置顶对话网格（无 List(selection:) 干扰，点击直接进入对话、长按弹出纯净预览窗）
            if !pinnedConversations.isEmpty {
                Section {
                    pinnedGrid(isSplitMode: isSplitMode)
                        .listRowInsets(EdgeInsets(top: 6, leading: isSplitMode ? 12 : 16, bottom: 12, trailing: isSplitMode ? 12 : 16))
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
                        let isMultiSelected = isSelecting && selectedIDs.contains(conv.id)
                        let isNavHighlighted = !isSplitMode && !isSelecting && navPath.last == conv.id
                        let isSplitSelected = isSplitMode && !isSelecting && activeSplitConversationID == conv.id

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
                                    openConversation(conv.id, inSplitMode: true)
                                } label: {
                                    ConversationRow(
                                        conversation: conv,
                                        matchedContact: matchedContact,
                                        isSelecting: false,
                                        isSelected: false,
                                        isSplitSelected: isSplitSelected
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
                        .listRowSeparator(isSplitSelected ? .hidden : .visible)
                        .listRowBackground(
                            isMultiSelected
                                ? Color(uiColor: .secondarySystemFill)
                                : (isNavHighlighted ? Color(uiColor: .systemFill) : Color.clear)
                        )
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
        // NavigationSplitView 展开态侧栏透明底色，完整透出系统原生液态毛玻璃抽屉（竖屏）与微灰侧栏材质（横屏）
        .scrollContentBackground(isSplitMode ? .hidden : .automatic)
        .navigationLinkIndicatorVisibility(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .navigationTitle(isSplitMode ? "" : (filterMode == .all ? "信息" : filterMode.rawValue))
        .navigationBarTitleDisplayMode(isSplitMode ? .inline : .large)
        .toolbar(resolvedTabBarVisibility(isSplitMode: isSplitMode), for: .tabBar)
        .safeAreaInset(edge: .bottom) {
            if isSelecting {
                selectionBottomBar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if isSplitMode {
                HStack {
                    Spacer()
                    Button {
                        showingNewMessageSheet = true
                    } label: {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 19, weight: .medium))
                            .foregroundStyle(.primary)
                            .frame(width: 44, height: 44)
                            .offset(y: -1)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .accessibilityLabel("新建信息")
                }
                .padding(.trailing, 16)
                .padding(.bottom, 12)
            }
        }
        .toolbar {
            if isSplitMode {
                // 展开态横屏/竖屏侧栏顶栏：严格复刻官方原生布局，右上角「筛选 ≡」+「编辑」并排
                if isSelecting {
                    ToolbarItem(placement: .topBarTrailing) {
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
                    }
                } else {
                    ToolbarItem(placement: .topBarTrailing) {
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
                        .tint(.primary)
                    }

                    ToolbarSpacer(.fixed, placement: .topBarTrailing)

                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button {
                                enterSelectionMode()
                            } label: {
                                Label("选择信息", systemImage: "checkmark.circle")
                            }

                            if store.totalUnreadMessages > 0 {
                                Button {
                                    store.markAllConversationsRead()
                                } label: {
                                    Label("全部标为已读", systemImage: "checkmark.message")
                                }
                            }
                        } label: {
                            Text("编辑")
                        }
                        .tint(.primary)
                    }
                }
            } else {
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
        }
        .confirmationDialog(
            "删除选中的 \(selectedIDs.count) 个对话？",
            isPresented: $showingBatchDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("删除", role: .destructive) {
                if let active = store.selectedConversationID, selectedIDs.contains(active) {
                    store.selectedConversationID = nil
                }
                navPath.removeAll { selectedIDs.contains($0) }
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
        }
    }

    private func exitSelectionMode() {
        Haptics.light()
        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
            isSelecting = false
            selectedIDs.removeAll()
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

    private func openConversation(_ id: UUID, inSplitMode: Bool) {
        store.markConversationRead(id)
        store.selectedConversationID = id
        if inSplitMode {
            // 展开竖屏在毛玻璃侧栏抽屉中选中对话后，自动收起侧栏回归全屏对话
            if !isCurrentlyLandscape {
                withAnimation {
                    splitColumnVisibility = .detailOnly
                }
            }
        } else {
            if navPath.last != id {
                navPath = [id]
            }
        }
    }

    private func otpBannerCard(sender: String, code: String, date: Date, conversationID: UUID, isSplitMode: Bool) -> some View {
        HStack(spacing: isSplitMode ? 10 : 12) {
            Image(systemName: "key.radiowaves.forward.fill")
                .font(.system(size: isSplitMode ? 16 : 18, weight: .semibold))
                .foregroundStyle(.blue)
                .frame(width: isSplitMode ? 34 : 38, height: isSplitMode ? 34 : 38)
                .background(Color.blue.opacity(0.14), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text("\(sender) · 验证码")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text(NativeTimeFormatter.shortLabel(for: date))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .fixedSize()
                }
                Text(code)
                    .font((isSplitMode ? Font.headline : Font.title3).weight(.bold).monospacedDigit())
                    .tracking(isSplitMode ? 1.2 : 2)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture {
                openConversation(conversationID, inSplitMode: isSplitMode)
            }

            Button {
                store.copyVerificationCode(code, sender: sender)
            } label: {
                // 使用显式居中 HStack 替代 Label，避免 List 默认 28pt Label 图标列导致复制图标偏左/基线错位
                HStack(alignment: .center, spacing: 5) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 13, weight: .semibold))
                    Text("复制")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, isSplitMode ? 12 : 14)
                .frame(height: 34)
                .contentShape(Capsule())
                .glassEffect(.regular.tint(.blue).interactive(), in: .capsule)
            }
            .buttonStyle(.plain)
            .fixedSize()
        }
        .padding(.horizontal, isSplitMode ? 12 : 14)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func pinnedGrid(isSplitMode: Bool) -> some View {
        let avatarSize: CGFloat = isSplitMode ? 64 : 76
        let gridSpacing: CGFloat = isSplitMode ? 10 : 14
        let cellPadH: CGFloat = isSplitMode ? 4 : 8

        return LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: gridSpacing), count: 3),
            spacing: isSplitMode ? 12 : 16
        ) {
            ForEach(pinnedConversations) { conv in
                let matchedContact = store.contact(matching: conv.phoneNumber)
                VStack(spacing: 7) {
                    ZStack(alignment: .topTrailing) {
                        // 100% 同步统一联系人头像规则（通讯录联系人用原图/扁平灰紫+姓氏或首字母，陌生号码用原生剪影）
                        if let matchedContact {
                            ContactAvatarView(contact: matchedContact, size: avatarSize, forceCircle: true)
                        } else if conv.isServiceSender {
                            ContactAvatarView(
                                initials: conv.avatarInitials,
                                symbol: conv.avatarSymbol,
                                imageData: nil,
                                style: conv.avatarHue,
                                size: avatarSize
                            )
                        } else {
                            ContactAvatarView(initials: "", size: avatarSize, isUnknownCaller: true)
                        }

                        if conv.unreadCount > 0 {
                            Circle()
                                .fill(Color.blue)
                                .frame(width: 14, height: 14)
                                .overlay(
                                    Circle()
                                        .stroke(Color(uiColor: .systemBackground), lineWidth: 2.5)
                                )
                                .offset(x: 2, y: 2)
                        }
                    }

                    Text(conv.senderName)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
                .padding(.vertical, 6)
                .padding(.horizontal, cellPadH)
                .frame(maxWidth: .infinity)
                .overlay {
                    NativeConversationPeekOverlay(
                        conversation: conv,
                        isSelected: isSplitMode ? (activeSplitConversationID == conv.id) : (navPath.last == conv.id),
                        highlightCornerRadius: 18,
                        onTap: { openConversation(conv.id, inSplitMode: isSplitMode) },
                        onCommitPreview: { openConversation(conv.id, inSplitMode: isSplitMode) },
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
                            .foregroundStyle(isSplitSelected ? Color.white.opacity(0.82) : Color.secondary)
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
        .background {
            if isSplitSelected {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.blue)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
            }
        }
        .contentShape(Rectangle())
    }
}
