import SwiftUI

struct MainTabView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var previousNonSearchTab: AppTab = .calls

    var body: some View {
        @Bindable var bindableStore = store

        ZStack {
            TabView(selection: $bindableStore.selectedTab) {
                Tab("通话", systemImage: "clock.fill", value: AppTab.calls) {
                    CallsView()
                }
                .badge(store.totalMissedCalls)

                Tab("信息", systemImage: "message.fill", value: AppTab.messages) {
                    MessagesView()
                }
                .badge(store.totalUnreadMessages)

                Tab("通讯录", systemImage: "person.crop.circle.fill", value: AppTab.contacts) {
                    ContactsView()
                }

                Tab("拨号键盘", systemImage: "circle.grid.3x3.fill", value: AppTab.keypad) {
                    KeypadView()
                }

                // 独立悬浮在底栏右侧的圆形液态玻璃搜索按钮：
                // .searchable 严格隔离在 UnifiedSearchView 内部，绝不污染拨号键盘/信息/通话/通讯录的顶栏，
                // 且退出搜索切回 previousNonSearchTab 时原样保留该 Tab 内部的实时子页面与滚动位置！
                Tab(value: AppTab.search, role: .search) {
                    UnifiedSearchView(onCancelSearch: {
                        store.searchText = ""
                        store.selectedTab = previousNonSearchTab
                    })
                }
            }
            .tabViewSearchActivation(.searchTabSelection)
            .tabBarMinimizeBehavior(.automatic)
            // 折叠/展开或横竖屏切换 SizeClass 时按新几何干净实例化 TabView，杜绝右侧竖排/底栏切换时 _UIBadgeView 红点脱轨飞出
            .id("\(horizontalSizeClass == .regular)-\(verticalSizeClass == .regular)")
            .onChange(of: store.selectedTab) { oldTab, newTab in
                if newTab == .search {
                    if oldTab != .search {
                        previousNonSearchTab = oldTab
                    }
                } else {
                    previousNonSearchTab = newTab
                }
            }
            .sheet(isPresented: $bindableStore.showingDeviceSheet) {
                DeviceDashboardSheet()
                    .presentationDetents([.large])
            }
            // 无过往短信记录时，以原生自下而上非全屏 Sheet 弹出「新信息」并预填收件人
            .sheet(item: $bindableStore.composeMessageRequest) { request in
                NewMessageSheet(
                    initialRecipient: request.recipientPhone,
                    initialRecipientName: request.recipientName
                ) { openedID in
                    store.pendingConversationIDToOpen = openedID
                    store.selectedTab = .messages
                }
            }

            // 改为与 iOS 原生电话一致的全屏淡入缩放过渡（取消 .fullScreenCover 从底部弹出的 sheet 动画）
            if let session = store.activeCall {
                Group {
                    if session.isIncoming && !session.isAnswered {
                        IncomingCallView(session: session)
                    } else {
                        ActiveCallView(session: session)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity.combined(with: .scale(scale: 1.03)))
                .zIndex(100)
            }
        }
        .animation(.easeInOut(duration: 0.26), value: store.activeCall != nil)
        .overlay(alignment: .top) {
            if let toast = store.toastMessage {
                GlassToastBanner(message: toast, symbol: store.toastSymbol)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }
}
