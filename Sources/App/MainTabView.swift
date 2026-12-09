import SwiftUI

struct MainTabView: View {
    @Environment(AppStore.self) private var store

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

            Tab(value: AppTab.search, role: .search) {
                UnifiedSearchView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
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
