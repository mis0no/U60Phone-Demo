import SwiftUI

enum CallFilterMode: String, CaseIterable {
    case all = "所有通话"
    case missed = "未接来电"
    case recorded = "含通话录音"
}

enum CallLayoutStyle: String, CaseIterable {
    case ios27 = "iOS 27 新布局"
    case classic = "经典布局"

    var subtitle: String {
        switch self {
        case .ios27: return "点击整行看详情，右侧圆钮直拨"
        case .classic: return "点击整行直拨，右侧 i 看详情"
        }
    }
}

struct CallsView: View {
    @Environment(AppStore.self) private var store
    @State private var filterMode: CallFilterMode = .all
    @State private var layoutStyle: CallLayoutStyle = .ios27
    @State private var selectedRecord: CallRecord?

    private var filteredRecords: [CallRecord] {
        switch filterMode {
        case .all:
            return store.callRecords
        case .missed:
            return store.callRecords.filter { $0.direction == .missed }
        case .recorded:
            return store.callRecords.filter(\.hasRecording)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if layoutStyle == .ios27 && !store.favoriteContacts.isEmpty && filterMode == .all {
                    favoritesSection
                }

                Section {
                    if filteredRecords.isEmpty {
                        ContentUnavailableView(
                            filterMode == .missed ? "无未接来电" : "暂无通话记录",
                            systemImage: "phone.fill",
                            description: Text("点击左上角可体验模拟来电，或前往拨号键盘呼出。")
                        )
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    } else {
                        ForEach(filteredRecords) { record in
                            CallRecordRow(
                                record: record,
                                layoutStyle: layoutStyle,
                                onCallTap: {
                                    store.startOutgoingCall(
                                        name: record.displayName,
                                        number: record.phoneNumber,
                                        region: record.region
                                    )
                                },
                                onInfoTap: {
                                    selectedRecord = record
                                }
                            )
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    store.deleteCallRecord(record.id)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }
                    }
                } header: {
                    if layoutStyle == .ios27 {
                        HStack {
                            Text(filterMode == .all ? "最近通话" : filterMode.rawValue)
                                .font(.headline)
                                .foregroundStyle(.primary)
                                .textCase(nil)
                            Spacer()
                            if filterMode != .all {
                                Button("显示全部") {
                                    withAnimation { filterMode = .all }
                                }
                                .font(.subheadline)
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle("通话")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        store.simulateIncomingCall()
                    } label: {
                        Label("模拟来电", systemImage: "phone.arrow.down.left.fill")
                    }
                }

                // 单层原生 Toolbar 液态玻璃胶囊（inToolbar: true 避免玻璃叠玻璃）
                ToolbarItem(placement: .topBarTrailing) {
                    GatewayStatusPillButton(
                        latencyMs: store.gateway.relayLatencyMs,
                        imsRegistered: store.gateway.imsRegistered,
                        inToolbar: true
                    ) {
                        store.showingDeviceSheet = true
                    }
                }

                ToolbarSpacer(.fixed, placement: .topBarTrailing)

                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Section("筛选通话") {
                            ForEach(CallFilterMode.allCases, id: \.self) { mode in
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

                        Section("视图布局") {
                            ForEach(CallLayoutStyle.allCases, id: \.self) { style in
                                Button {
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                        layoutStyle = style
                                    }
                                    store.showToast("已切换为\(style.rawValue)：\(style.subtitle)", symbol: "rectangle.stack.fill")
                                } label: {
                                    if layoutStyle == style {
                                        Label(style.rawValue, systemImage: "checkmark")
                                    } else {
                                        Text(style.rawValue)
                                    }
                                }
                            }
                        }

                        Section("快捷测试") {
                            Button {
                                store.simulateIncomingCall()
                            } label: {
                                Label("触发模拟联通来电", systemImage: "phone.connection.fill")
                            }
                            Button {
                                store.simulateIncomingOTPSMS()
                            } label: {
                                Label("触发模拟银行验证码", systemImage: "message.badge.filled.fill")
                            }
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease")
                    }
                }
            }
            .navigationDestination(item: $selectedRecord) { record in
                CallDetailView(record: record)
            }
        }
    }

    private var favoritesSection: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(store.favoriteContacts) { contact in
                        Button {
                            store.startOutgoingCall(
                                name: contact.name,
                                number: contact.phoneNumber,
                                region: contact.region
                            )
                        } label: {
                            VStack(spacing: 7) {
                                ZStack(alignment: .bottomTrailing) {
                                    ContactAvatarView(
                                        initials: contact.avatarInitials,
                                        symbol: contact.avatarSymbol,
                                        style: contact.avatarHue,
                                        size: 62
                                    )

                                    Image(systemName: "phone.fill")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 22, height: 22)
                                        .background(Color.green, in: Circle())
                                        .overlay(
                                            Circle()
                                                .stroke(Color(uiColor: .systemBackground), lineWidth: 2)
                                        )
                                }

                                Text(contact.name)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Text("联通")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(width: 72)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0))
            .listRowSeparator(.hidden)
        } header: {
            Text("个人收藏")
                .font(.headline)
                .foregroundStyle(.primary)
                .textCase(nil)
        }
    }
}

private struct CallRecordRow: View {
    let record: CallRecord
    let layoutStyle: CallLayoutStyle
    let onCallTap: () -> Void
    let onInfoTap: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            if layoutStyle == .ios27 {
                ContactAvatarView(
                    initials: record.avatarInitials,
                    symbol: record.avatarSymbol,
                    style: record.avatarHue,
                    size: 40
                )
            } else {
                Image(systemName: directionIcon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(record.direction == .missed ? .red : .secondary)
                    .frame(width: 20)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(record.displayName)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(record.direction == .missed ? .red : .primary)
                        .lineLimit(1)

                    if record.callCount > 1 {
                        Text("(\(record.callCount))")
                            .font(.body.weight(.medium))
                            .foregroundStyle(record.direction == .missed ? .red : .secondary)
                    }
                }

                HStack(spacing: 5) {
                    if layoutStyle == .ios27 {
                        Image(systemName: directionIcon)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(record.direction == .missed ? .red : .secondary)
                    }

                    Text("\(record.region)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    if record.hasRecording {
                        Image(systemName: "waveform")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.green)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.green.opacity(0.14), in: Capsule())
                    }
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: 12) {
                Text(NativeTimeFormatter.shortLabel(for: record.date))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if layoutStyle == .ios27 {
                    // iOS 26/27 新版右侧圆形电话按钮（点击直接拨打）
                    Button(action: onCallTap) {
                        Image(systemName: "phone.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.blue)
                            .frame(width: 36, height: 36)
                            .background(Color(uiColor: .secondarySystemFill), in: Circle())
                    }
                    .buttonStyle(.plain)
                } else {
                    // 经典视图右侧 i 详情按钮
                    Button(action: onInfoTap) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 20))
                            .foregroundStyle(.blue)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture {
            if layoutStyle == .ios27 {
                onInfoTap()
            } else {
                onCallTap()
            }
        }
    }

    private var directionIcon: String {
        switch record.direction {
        case .outgoing:
            return "phone.arrow.up.right.fill"
        case .incoming:
            return "phone.arrow.down.left.fill"
        case .missed:
            return "phone.arrow.down.left.fill"
        }
    }
}
