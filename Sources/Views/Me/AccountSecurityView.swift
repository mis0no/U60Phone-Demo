import SwiftUI

struct AccountSecurityView: View {
    @Environment(VoxoraStore.self) private var store
    @State private var currentPassword = ""
    @State private var newPassword = ""
    @State private var showChangePassword = false
    @State private var showSignOutConfirm = false

    var body: some View {
        List {
            if let acct = store.currentAccount {
                Section("账号与成员权限") {
                    LabeledContent("账号", value: acct.accountEmail)
                    LabeledContent("成员角色", value: acct.role.rawValue)
                    LabeledContent("逻辑设备", value: "\(acct.logicalDeviceName) (\(acct.logicalDeviceID))")
                    LabeledContent("动态验证码 (TOTP)", value: acct.totpEnabled ? "已启用" : "未启用")
                    LabeledContent("服务端地址", value: acct.serverEndpoint)
                }

                Section("当前角色权限矩阵") {
                    permissionRow("授权新网关加入（6 位码）", allowed: acct.role.canApproveGateway)
                    permissionRow("发起呼叫与发送短信", allowed: acct.role.canPlaceCallsAndSMS)
                    permissionRow("删除通话/短信历史记录", allowed: acct.role.canDeleteRecords)
                    permissionRow("查看并撤销其他设备会话", allowed: acct.role.canRevokeSessions)
                    permissionRow("确认网关语音留言回执删除", allowed: acct.role.canAckVoicemailDelete)
                }
            }

            Section("已登录设备会话") {
                ForEach(store.sessions) { sess in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(sess.deviceName)
                                    .font(.body.weight(.medium))
                                if sess.isCurrentSession {
                                    Text("本机")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.green.opacity(0.16), in: Capsule())
                                        .foregroundStyle(.green)
                                }
                            }
                            Text("\(sess.platform) · \(sess.ipMasked) · 活跃于 \(TimeFormatHelper.shortLabel(for: sess.lastActiveAt))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if sess.isRevoked {
                            Text("已撤销")
                                .font(.caption)
                                .foregroundStyle(.red)
                        } else if !sess.isCurrentSession {
                            Button("撤销", role: .destructive) {
                                store.revokeSession(sess.id)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }
            }

            Section("安全操作") {
                Button {
                    showChangePassword = true
                } label: {
                    Label("变更登录密码", systemImage: "key.fill")
                }

                Button("测试：服务端撤销失败不假装退出") {
                    _ = store.signOut(simulateServerFailure: true)
                }
                .foregroundStyle(.orange)

                Button(role: .destructive) {
                    showSignOutConfirm = true
                } label: {
                    Label("退出登录并安全清理本机凭据", systemImage: "rectangle.portrait.and.arrow.right")
                }
            }
        }
        .navigationTitle("账号与会话安全")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showChangePassword) {
            NavigationStack {
                Form {
                    SecureField("当前密码", text: $currentPassword)
                    SecureField("新密码（至少 10 位）", text: $newPassword)
                    Button("确认修改密码") {
                        currentPassword = ""
                        newPassword = ""
                        showChangePassword = false
                        store.showToast("密码已更新，其余旧会话将按策略轮换")
                    }
                    .disabled(currentPassword.isEmpty || newPassword.count < 10)
                }
                .navigationTitle("变更密码")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("取消") { showChangePassword = false }
                    }
                }
            }
        }
        .alert("确认退出登录？", isPresented: $showSignOutConfirm) {
            Button("确认撤销并退出", role: .destructive) {
                _ = store.signOut(simulateServerFailure: false)
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("系统将先向服务端确认撤销当前会话，再安全清理 Keychain 凭据并停止活动连接；本机防降级更新水位与系统短信/通话记录不受影响。")
        }
    }

    private func permissionRow(_ title: String, allowed: Bool) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
            Spacer()
            Image(systemName: allowed ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(allowed ? .green : .secondary)
        }
    }
}
