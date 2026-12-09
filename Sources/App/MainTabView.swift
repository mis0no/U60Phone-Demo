import SwiftUI

struct MainTabView: View {
    @Environment(AppStore.self) private var store
    @State private var previousNonSearchTab: AppTab = .calls

    var body: some View {
        @Bindable var bindableStore = store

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
        .tabBarMinimizeBehavior(.onScrollDown)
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
