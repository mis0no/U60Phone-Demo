import SwiftUI

struct RootTabView: View {
    @Environment(VoxoraStore.self) private var store

    private var totalUnreadMessages: Int {
        store.conversations.reduce(0) { $0 + $1.unreadCount }
    }

    var body: some View {
        @Bindable var bindableStore = store

        ZStack {
            if store.currentAccount == nil {
                LoginView()
                    .transition(.opacity)
            } else {
                TabView(selection: $bindableStore.selectedTab) {
                    Tab("通话", systemImage: "clock.fill", value: MainTab.calls) {
                        CallsTabView()
                    }

                    Tab("联系人", systemImage: "person.crop.circle.fill", value: MainTab.contacts) {
                        ContactsTabView()
                    }

                    Tab("拨号键盘", systemImage: "circle.grid.3x3.fill", value: MainTab.keypad) {
                        KeypadTabView()
                    }

                    Tab("消息", systemImage: "message.fill", value: MainTab.messages) {
                        MessagesTabView()
                    }
                    .badge(totalUnreadMessages)

                    Tab("我的", systemImage: "person.badge.shield.checkmark.fill", value: MainTab.me) {
                        MeTabView()
                    }
                }
            }

            // 拨号或来电立即进入统一全屏通话页面（不设中间过渡页）
            if let activeCall = store.activeCall {
                ActiveCallOverlay(call: activeCall)
                    .transition(.opacity.combined(with: .scale(scale: 1.02)))
                    .zIndex(20)
            }

            // 顶部轻量提示胶囊
            if let toast = store.toastMessage {
                VStack {
                    Text(toast)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassEffect(.regular, in: .capsule)
                        .padding(.top, 8)
                        .padding(.horizontal, 20)
                    Spacer()
                }
                .allowsHitTesting(false)
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(30)
            }
        }
        .animation(.easeInOut(duration: 0.24), value: store.activeCall != nil)
        .animation(.easeInOut(duration: 0.22), value: store.toastMessage != nil)
        .alert(
            "线路路由提醒",
            isPresented: Binding(
                get: { store.callRoutingAlertMessage != nil },
                set: { if !$0 { store.callRoutingAlertMessage = nil } }
            )
        ) {
            Button("前往选择线路") {
                store.callRoutingAlertMessage = nil
                store.selectedTab = .me
            }
            Button("知道了", role: .cancel) {
                store.callRoutingAlertMessage = nil
            }
        } message: {
            Text(store.callRoutingAlertMessage ?? "")
        }
        .sheet(item: $bindableStore.pendingExternalCall) { pending in
            ExternalCallConfirmSheet(pending: pending)
                .presentationDetents([.medium])
        }
    }
}

/// 外部深链呼叫安全确认弹窗（Section 5.8：不可信深链不得静默直接拨号）
private struct ExternalCallConfirmSheet: View {
    @Environment(VoxoraStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let pending: PendingExternalCallConfirmation

    var body: some View {
        NavigationStack {
            Form {
                Section("呼叫来源核验") {
                    LabeledContent("来源", value: pending.sourceDescription)
                    LabeledContent("目标号码", value: PhoneNumberHelper.formatDisplay(pending.rawNumber))
                    if let line = store.resolvedLine(for: store.defaultVoiceBinding) {
                        LabeledContent("将使用默认拨号卡", value: "\(line.line.shortDisplayLabel) · \(line.gateway.reportedSystemName)")
                    } else {
                        Text("未配置有效默认拨号卡，请先前往「我的」设置。")
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    Button {
                        let num = pending.rawNumber
                        dismiss()
                        store.placeCall(to: num, idempotencyKey: "ext:\(pending.id.uuidString)")
                    } label: {
                        Label("确认通过 VOXORA 呼叫", systemImage: "phone.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.resolvedLine(for: store.defaultVoiceBinding) == nil)
                } footer: {
                    Text("为防止恶意链接静默触发跨网关呼叫，所有外部 URL 均需人工核对号码与目标 SIM 线路。")
                }
            }
            .navigationTitle("确认外部呼叫")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }
}
