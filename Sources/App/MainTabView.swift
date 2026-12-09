import SwiftUI

struct MainTabView: View {
    @Environment(AppStore.self) private var store
    @FocusState private var isSearchFocused: Bool
    @State private var previousNonSearchTab: AppTab = .calls

    var body: some View {
        @Bindable var bindableStore = store

        TabView(selection: $bindableStore.selectedTab) {
            Tab("通话", systemImage: "phone.fill", value: AppTab.calls) {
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

            // 独立悬浮在底栏右侧的圆形液态玻璃搜索按钮（参考图 1/3/4）
            Tab(value: AppTab.search, role: .search) {
                UnifiedSearchView()
            }
        }
        // iOS 26/27 原生底部搜索栏联动：点击独立搜索按钮直接拉起键盘与底部液态玻璃搜索条
        .searchable(text: $bindableStore.searchText, prompt: "搜索")
        .searchFocused($isSearchFocused)
        .tabViewSearchActivation(.searchTabSelection)
        .tabBarMinimizeBehavior(.onScrollDown)
        .onChange(of: store.selectedTab) { oldTab, newTab in
            if newTab == .search {
                if oldTab != .search {
                    previousNonSearchTab = oldTab
                }
                Task {
                    try? await Task.sleep(for: .milliseconds(80))
                    isSearchFocused = true
                }
            } else {
                previousNonSearchTab = newTab
                if isSearchFocused {
                    isSearchFocused = false
                }
            }
        }
        .onChange(of: isSearchFocused) { wasFocused, nowFocused in
            // 当用户点击搜索条右侧 X 取消搜索且输入框为空时，自动返回上一页而非停留在搜索页
            if wasFocused && !nowFocused && store.selectedTab == .search && store.searchText.isEmpty {
                store.selectedTab = previousNonSearchTab
            }
        }
        .sheet(isPresented: $bindableStore.showingDeviceSheet) {
            DeviceDashboardSheet()
                .presentationDetents([.large])
        }
        .fullScreenCover(
            isPresented: Binding(
                get: { store.activeCall != nil },
                set: { isPresented in
                    if !isPresented {
                        store.declineOrEndCall()
                    }
                }
            )
        ) {
            if let session = store.activeCall {
                if session.isIncoming && !session.isAnswered {
                    IncomingCallView(session: session)
                } else {
                    ActiveCallView(session: session)
                }
            }
        }
        .overlay(alignment: .top) {
            if let toast = store.toastMessage {
                GlassToastBanner(message: toast, symbol: store.toastSymbol)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }
}
