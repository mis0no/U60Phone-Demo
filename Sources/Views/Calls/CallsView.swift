import SwiftUI

enum CallFilterMode: String, CaseIterable {
    case all = "所有通话"
    case missed = "未接来电"
    case recorded = "含通话录音"
    case voicemail = "语音信箱"
    case spam = "垃圾来电"

    var symbolName: String {
        switch self {
        case .all: return "phone"
        case .missed: return "app.badge"
        case .recorded: return "waveform.mid"
        case .voicemail: return "recordingtape"
        case .spam: return "xmark.bin"
        }
    }

    var navigationTitleText: String {
        self == .all ? "通话" : rawValue
    }
}

private struct CallContactSheetTarget: Identifiable {
    let id = UUID()
    let displayName: String
    let phoneNumber: String
}

struct CallsView: View {
    @Environment(AppStore.self) private var store
    @State private var filterMode: CallFilterMode = .all
    @State private var selectedRecord: CallRecord?
    @State private var isSelecting: Bool = false
    @State private var selectedIDs: Set<UUID> = []
    @State private var addToExistingTarget: CallContactSheetTarget?
    @State private var newContactTarget: CallContactSheetTarget?

    private var filteredRecords: [CallRecord] {
        switch filterMode {
        case .all:
            return store.callRecords.filter { !$0.isSpam }
        case .missed:
            return store.callRecords.filter { $0.direction == .missed && !$0.isSpam }
        case .recorded:
            return store.callRecords.filter(\.hasRecording)
        case .voicemail:
            return store.callRecords.filter(\.hasVoicemail)
        case .spam:
            return store.callRecords.filter(\.isSpam)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                // 已按要求彻底取消通话页顶部置顶/收藏条，直接呈现原生通话记录列表
                Section {
                    if filteredRecords.isEmpty {
                        ContentUnavailableView(
                            emptyTitle,
                            systemImage: filterMode.symbolName,
                            description: Text("当前分类暂无通话记录。")
                        )
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    } else {
                        ForEach(filteredRecords) { record in
                            let matchedImage = store.contact(matching: record.phoneNumber)?.avatarImageData
                            CallRecordRow(
                                record: record,
                                avatarImageData: matchedImage,
                                isSelecting: isSelecting,
                                isSelected: selectedIDs.contains(record.id),
                                onRowTap: {
                                    if isSelecting {
                                        toggleSelection(record.id)
                                    } else {
                                        selectedRecord = record
                                    }
                                },
                                onCallTap: {
                                    store.startOutgoingCall(
                                        name: record.displayName,
                                        number: record.phoneNumber,
                                        region: record.region
                                    )
                                }
                            )
                            .listRowInsets(EdgeInsets())
                            // 严格复刻参考图 2 通话长按扩展菜单（除 Ask Siri 外全部保留并实装功能）
                            .contextMenu {
                                Section {
                                    Button {
                                        store.startOutgoingCall(
                                            name: record.displayName,
                                            number: record.phoneNumber,
                                            region: record.region
                                        )
                                    } label: {
                                        Label("呼叫", systemImage: "phone")
                                    }

                                    Button {
                                        _ = store.startOrOpenConversation(recipient: record.phoneNumber, initialText: "")
                                        store.selectedTab = .messages
                                        store.showToast("已打开与「\(record.displayName)」的信息", symbol: "message.fill")
                                    } label: {
                                        Label("信息", systemImage: "message")
                                    }

                                    Button {
                                        addToExistingTarget = CallContactSheetTarget(
                                            displayName: record.displayName,
                                            phoneNumber: record.phoneNumber
                                        )
                                    } label: {
                                        Label("添加到现有联系人", systemImage: "person.crop.circle.badge.plus")
                                    }

                                    Button {
                                        newContactTarget = CallContactSheetTarget(
                                            displayName: record.displayName,
                                            phoneNumber: record.phoneNumber
                                        )
                                    } label: {
                                        Label("新建联系人", systemImage: "person.crop.circle")
                                    }
                                }

                                Section {
                                    Button(role: .destructive) {
                                        store.deleteCallRecord(record.id)
                                    } label: {
                                        Label("删除", systemImage: "trash")
                                    }
                                }
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: !isSelecting) {
                                if !isSelecting {
                                    Button(role: .destructive) {
                                        store.deleteCallRecord(record.id)
                                    } label: {
                                        Label("删除", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .navigationTitle(filterMode.navigationTitleText)
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                if isSelecting {
                    selectionActionBar
                }
            }
            .toolbar {
                // 左上角：严格复刻参考图「编辑」菜单（含选择多选模式）
                ToolbarItem(placement: .topBarLeading) {
                    if isSelecting {
                        Button("完成") {
                            exitSelectionMode()
                        }
                        .fontWeight(.semibold)
                    } else {
                        Menu {
                            Section {
                                Button {
                                    store.showingDeviceSheet = true
                                } label: {
                                    Label("我的联通主卡 · U60 Pro", systemImage: "person.crop.circle")
                                }
                            }

                            Section {
                                Button {
                                    store.showToast("语音信箱问候语将在正式版接入服务端", symbol: "waveform")
                                } label: {
                                    Label("编辑语音信箱问候语", systemImage: "waveform")
                                }

                                Button {
                                    store.selectedTab = .contacts
                                    store.showToast("请在通讯录中选择联系人添加收藏", symbol: "star")
                                } label: {
                                    Label("添加个人收藏", systemImage: "star")
                                }

                                Button {
                                    Haptics.light()
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                        isSelecting = true
                                        selectedIDs.removeAll()
                                    }
                                } label: {
                                    Label("选择", systemImage: "checkmark.circle")
                                }
                            }

                            Section("Demo 调试（正式版移除）") {
                                Button {
                                    store.simulateIncomingCall()
                                } label: {
                                    Label("触发模拟联通来电", systemImage: "phone.arrow.down.left")
                                }

                                Button {
                                    store.simulateIncomingOTPSMS()
                                } label: {
                                    Label("触发模拟银行验证码", systemImage: "message.badge.filled.fill")
                                }
                            }
                        } label: {
                            Text("编辑")
                        }
                    }
                }

                // 右上角：5 项精简筛选菜单，图标严格对齐参考图与 SF Symbols
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        ForEach(CallFilterMode.allCases, id: \.self) { mode in
                            Button {
                                filterMode = mode
                            } label: {
                                Label(mode.rawValue, systemImage: mode.symbolName)
                            }
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease")
                            .foregroundStyle(filterMode == .all ? Color.primary : Color.blue)
                    }
                }
            }
            .navigationDestination(item: $selectedRecord) { record in
                CallDetailView(record: record)
            }
            .sheet(item: $addToExistingTarget) { target in
                AddToExistingContactSheet(phoneNumber: target.phoneNumber) { contact in
                    store.addPhoneNumber(target.phoneNumber, toContactID: contact.id)
                    addToExistingTarget = nil
                }
            }
            .sheet(item: $newContactTarget) { target in
                SystemNewContactSheet(prefillPhone: target.phoneNumber) { created in
                    newContactTarget = nil
                    if let created {
                        store.addContact(created)
                    }
                }
                .ignoresSafeArea()
            }
        }
    }

    private var emptyTitle: String {
        switch filterMode {
        case .all: return "暂无通话记录"
        case .missed: return "无未接来电"
        case .recorded: return "无通话录音"
        case .voicemail: return "无语音信箱"
        case .spam: return "无垃圾来电"
        }
    }

    private var selectionActionBar: some View {
        GlassEffectContainer(spacing: 12) {
            HStack {
                Button("全选") {
                    Haptics.light()
                    selectedIDs = Set(filteredRecords.map(\.id))
                }
                .font(.subheadline.weight(.medium))

                Spacer()

                Text("已选 \(selectedIDs.count) 项")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Spacer()

                Button("删除", role: .destructive) {
                    Haptics.medium()
                    store.deleteCallRecords(selectedIDs)
                    exitSelectionMode()
                }
                .font(.subheadline.weight(.semibold))
                .disabled(selectedIDs.isEmpty)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .glassEffect(.regular, in: .capsule)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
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

    private func exitSelectionMode() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
            isSelecting = false
            selectedIDs.removeAll()
        }
    }
}

/// 实装「添加到现有联系人」选择面板：点选任意联系人即可真正将号码合并写入
private struct AddToExistingContactSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let phoneNumber: String
    let onSelect: (PhoneContact) -> Void

    @State private var filterText: String = ""

    private var candidates: [PhoneContact] {
        let q = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        let sorted = store.contacts.sorted { $0.name < $1.name }
        guard !q.isEmpty else { return sorted }
        return sorted.filter {
            $0.name.localizedCaseInsensitiveContains(q) || $0.phoneNumber.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("选择要添加号码 \(phoneNumber) 的联系人") {
                    ForEach(candidates) { contact in
                        Button {
                            onSelect(contact)
                        } label: {
                            HStack(spacing: 12) {
                                ContactAvatarView(
                                    initials: contact.avatarInitials,
                                    symbol: contact.avatarSymbol,
                                    imageData: contact.avatarImageData,
                                    style: contact.avatarHue,
                                    size: 38,
                                    roundedSquare: contact.avatarImageData != nil
                                )
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(contact.name)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Text(contact.phoneNumber)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .foregroundStyle(.primary)
                    }
                }
            }
            .searchable(text: $filterText, prompt: "搜索联系人")
            .navigationTitle("添加到现有联系人")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }
}

private struct CallRecordRow: View {
    let record: CallRecord
    let avatarImageData: Data?
    let isSelecting: Bool
    let isSelected: Bool
    let onRowTap: () -> Void
    let onCallTap: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            // 严格复刻参考图 1 实测行高（74pt）、43pt 头像、16pt 左边距与文字左缘对齐分隔线
            Button(action: onRowTap) {
                HStack(spacing: 12) {
                    if isSelecting {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 22))
                            .foregroundStyle(isSelected ? Color.blue : Color.secondary)
                    }

                    ContactAvatarView(
                        initials: record.avatarInitials,
                        symbol: record.avatarSymbol,
                        imageData: avatarImageData,
                        style: record.avatarHue,
                        size: 43,
                        roundedSquare: avatarImageData != nil
                    )

                    VStack(alignment: .leading, spacing: 4) {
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
                            Image(systemName: directionIcon)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(record.direction == .missed ? .red : .secondary)

                            Text(record.region)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)

                            // 录音标识：回归简洁 waveform.mid 图标胶囊，配色改为 iOS 系统蓝
                            if record.hasRecording {
                                Image(systemName: "waveform.mid")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.blue)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(Color.blue.opacity(0.14), in: Capsule())
                            }
                        }
                    }
                    .alignmentGuide(.listRowSeparatorLeading) { dimensions in
                        dimensions[.leading]
                    }

                    Spacer(minLength: 8)

                    Text(NativeTimeFormatter.shortLabel(for: record.date))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.leading, 16)
                .padding(.trailing, isSelecting ? 16 : 10)
                .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(NativeRowPressStyle())

            // 右侧独立圆形系统蓝电话按钮（.borderless 防穿透）
            if !isSelecting {
                Button(action: onCallTap) {
                    Image(systemName: "phone.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.blue)
                        .frame(width: 36, height: 36)
                        .background(Color(uiColor: .secondarySystemFill), in: Circle())
                }
                .buttonStyle(.borderless)
                .padding(.trailing, 16)
            }
        }
    }

    private var directionIcon: String {
        switch record.direction {
        case .outgoing:
            return "phone.arrow.up.right.fill"
        case .incoming, .missed:
            return "phone.arrow.down.left.fill"
        }
    }
}
