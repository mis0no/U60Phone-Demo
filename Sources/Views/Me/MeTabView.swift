import SwiftUI
import UserNotifications

struct MeTabView: View {
    @Environment(VoxoraStore.self) private var store

    private var onlineGatewayCount: Int {
        store.gateways.filter { $0.status == .online }.count
    }

    private var unplayedVoicemailCount: Int {
        store.voicemails.filter { !$0.isPlayed }.count
    }

    var body: some View {
        @Bindable var bindableStore = store

        NavigationStack {
            List {
                // 1. 账号与角色概览
                if let account = store.currentAccount {
                    Section {
                        NavigationLink {
                            AccountSecurityView()
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "person.crop.circle.fill")
                                    .font(.system(size: 46))
                                    .foregroundStyle(.tint)

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(account.displayName)
                                        .font(.headline)
                                    Text(account.accountEmail)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                    HStack(spacing: 6) {
                                        Text(account.role.rawValue)
                                            .font(.caption2.weight(.semibold))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(Color.blue.opacity(0.14), in: Capsule())
                                            .foregroundStyle(.blue)

                                        if account.isEvaluationSandbox {
                                            Text("离线评估模式")
                                                .font(.caption2.weight(.semibold))
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 2)
                                                .background(Color.orange.opacity(0.16), in: Capsule())
                                                .foregroundStyle(.orange)
                                        }
                                    }
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }

                // 2. 网关设备与默认拨号卡 / 默认短信卡（独立保存）
                Section("设备与 SIM 线路") {
                    NavigationLink {
                        GatewaysManageView()
                    } label: {
                        LabeledContent {
                            Text("\(onlineGatewayCount)/\(store.gateways.count) 在线")
                                .foregroundStyle(onlineGatewayCount > 0 ? .green : .orange)
                        } label: {
                            Label("网关与配对管理", systemImage: "server.rack")
                        }
                    }

                    NavigationLink {
                        DefaultLineSelectionView(mode: .voice)
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            LabeledContent {
                                Text(store.defaultVoiceBinding?.cachedCarrierName ?? "未选择")
                                    .foregroundStyle(.secondary)
                            } label: {
                                Label("默认拨号卡", systemImage: "phone.badge.checkmark")
                            }
                            if let warn = store.lineSelectionWarning(for: store.defaultVoiceBinding) {
                                Text(warn)
                                    .font(.caption2)
                                    .foregroundStyle(.red)
                            }
                        }
                    }

                    NavigationLink {
                        DefaultLineSelectionView(mode: .sms)
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            LabeledContent {
                                Text(store.defaultSMSBinding?.cachedCarrierName ?? "未选择")
                                    .foregroundStyle(.secondary)
                            } label: {
                                Label("默认短信卡", systemImage: "message.badge.filled.fill")
                            }
                            if let warn = store.lineSelectionWarning(for: store.defaultSMSBinding) {
                                Text(warn)
                                    .font(.caption2)
                                    .foregroundStyle(.red)
                            }
                        }
                    }
                }

                // 3. 语音信箱与本机通话录音（明显独立入口）
                Section("留言与本地录音") {
                    NavigationLink {
                        VoicemailListView()
                    } label: {
                        LabeledContent {
                            if unplayedVoicemailCount > 0 {
                                Text("\(unplayedVoicemailCount) 条未听")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.blue, in: Capsule())
                            } else {
                                Text("\(store.voicemails.count) 条")
                                    .foregroundStyle(.secondary)
                            }
                        } label: {
                            Label("语音信箱", systemImage: "recordingtape")
                        }
                    }

                    NavigationLink {
                        RecordingsListView()
                    } label: {
                        LabeledContent {
                            Text("\(store.recordings.count) 份本机文件")
                                .foregroundStyle(.secondary)
                        } label: {
                            Label("通话录音（仅存本机）", systemImage: "waveform.circle")
                        }
                    }
                }

                // 4. 通知权限与锁屏预览
                Section("通知与隐私") {
                    HStack {
                        Label("通知权限", systemImage: "bell.badge")
                        Spacer()
                        Text(notificationStatusLabel)
                            .foregroundStyle(store.notificationAuthStatus == .authorized ? .green : .orange)
                        if store.notificationAuthStatus != .authorized {
                            Button("申请") {
                                Task { await store.requestNotificationAuthorization() }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }

                    Toggle(isOn: $bindableStore.showSMSBodyPreviewInNotifications) {
                        Label("通知中显示短信正文预览", systemImage: "eye")
                    }
                }

                // 5. 外观与系统适配
                Section("外观") {
                    Picker(selection: $bindableStore.themePreference) {
                        ForEach(AppThemePreference.allCases) { theme in
                            Text(theme.rawValue).tag(theme)
                        }
                    } label: {
                        Label("主题外观", systemImage: "circle.lefthalf.filled")
                    }
                }

                // 6. 应用更新、系统集成与白名单诊断
                Section("更新与系统诊断") {
                    NavigationLink {
                        UpdateAndDiagnosticsView()
                    } label: {
                        LabeledContent {
                            Text("v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0")")
                                .foregroundStyle(.secondary)
                        } label: {
                            Label("应用更新、系统能力与安全诊断", systemImage: "checkmark.shield")
                        }
                    }
                }
            }
            .navigationTitle("我的")
            .navigationBarTitleDisplayMode(.large)
        }
    }

    private var notificationStatusLabel: String {
        switch store.notificationAuthStatus {
        case .authorized, .provisional, .ephemeral: return "已开启"
        case .denied: return "已拒绝"
        case .notDetermined: return "未申请"
        @unknown default: return "未知"
        }
    }
}

private struct DefaultLineSelectionView: View {
    enum LineMode { case voice, sms }

    @Environment(VoxoraStore.self) private var store
    let mode: LineMode

    private var currentBinding: DefaultLineBinding? {
        mode == .voice ? store.defaultVoiceBinding : store.defaultSMSBinding
    }

    var body: some View {
        List {
            Section {
                ForEach(store.gateways) { gw in
                    ForEach(gw.simLines) { line in
                        Button {
                            if mode == .voice {
                                store.setDefaultVoiceLine(gateway: gw, line: line)
                            } else {
                                store.setDefaultSMSLine(gateway: gw, line: line)
                            }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(line.shortDisplayLabel)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Text("\(gw.reportedSystemName) (\(gw.gatewayType.rawValue)) · \(line.phoneNumber)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if currentBinding?.simLineID == line.id && currentBinding?.gatewayID == gw.id {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.blue)
                                        .fontWeight(.semibold)
                                }
                            }
                        }
                    }
                }
            } footer: {
                Text("默认拨号卡与默认短信卡相互独立，绑定账号、逻辑设备、网关与实际线路。网关清单未加载时绝不清空已保存设置。")
            }
        }
        .navigationTitle(mode == .voice ? "默认拨号卡" : "默认短信卡")
        .navigationBarTitleDisplayMode(.inline)
    }
}
