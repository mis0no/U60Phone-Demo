import SwiftUI
import UIKit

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
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var navPath: [UUID] = []
    @State private var filterMode: CallFilterMode = .all
    @State private var isSelecting: Bool = false
    @State private var selectedIDs: Set<UUID> = []
    @State private var addToExistingTarget: CallContactSheetTarget?
    @State private var newContactTarget: CallContactSheetTarget?
    @State private var listScrollOffset: CGFloat = 0

    private var activeSplitRecord: CallRecord? {
        if let id = store.selectedCallRecordID,
           let matched = filteredRecords.first(where: { $0.id == id }) {
            return matched
        }
        return filteredRecords.first
    }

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
        GeometryReader { rootGeo in
            // 使用真实 UIWindow 宽高判断横竖屏，防止键盘或底部弹层临时压缩高度误触分屏切换
            let fullW = rootGeo.size.width + rootGeo.safeAreaInsets.leading + rootGeo.safeAreaInsets.trailing
            let fullH = rootGeo.size.height + rootGeo.safeAreaInsets.top + rootGeo.safeAreaInsets.bottom
            let windowBounds: CGRect? = {
                let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
                return (scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first)?.bounds
            }()
            let isLandscapeOrientation = windowBounds.map { $0.width > $0.height } ?? (fullW > fullH)
            // 仅在 iPhone Duo 展开横屏（宽 > 高）启用 50/50 平行双栏；
            // 展开竖屏（沿长边拿起，高 >= 宽）与直板机/折叠态一致，每屏仅显示一级菜单，点击推入二级详情！
            let isSplitMode = (horizontalSizeClass == .regular && isLandscapeOrientation)
            let isFoldedDuo = (!isSplitMode && rootGeo.safeAreaInsets.trailing >= 44)
            let isUnfoldedPortrait = (horizontalSizeClass == .regular && !isSplitMode)

            Group {
                if isSplitMode {
                    let leftPaneW = max(250, floor(fullW * 0.5) - rootGeo.safeAreaInsets.leading)

                    HStack(spacing: 0) {
                        NavigationStack {
                            callsListContent(isSplitMode: true, isFoldedDuo: false, isUnfoldedPortrait: false)
                                .background(ClearSplitLeftTrailingSafeArea())
                        }
                        .frame(width: leftPaneW)
                        .frame(maxHeight: .infinity)
                        .ignoresSafeArea(.container, edges: .trailing)

                        Rectangle()
                            .fill(Color(uiColor: .separator).opacity(0.45))
                            .frame(width: 0.5)
                            .ignoresSafeArea()

                        NavigationStack {
                            if let record = activeSplitRecord {
                                CallDetailView(record: record)
                                    .id(record.id)
                            } else {
                                ContentUnavailableView(
                                    emptyTitle,
                                    systemImage: filterMode.symbolName,
                                    description: Text("选择左侧任意通话记录查看详情与录音转写。")
                                )
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    NavigationStack(path: $navPath) {
                        callsListContent(isSplitMode: false, isFoldedDuo: isFoldedDuo, isUnfoldedPortrait: isUnfoldedPortrait)
                            .navigationDestination(for: UUID.self) { recordID in
                                if let record = store.callRecords.first(where: { $0.id == recordID }) {
                                    CallDetailView(record: record)
                                } else {
                                    ContentUnavailableView("通话记录不存在", systemImage: "phone")
                                }
                            }
                    }
                    .overlay(alignment: .topTrailing) {
                        if navPath.isEmpty && (isFoldedDuo || isUnfoldedPortrait) {
                            let effectiveOffset: CGFloat = isSelecting ? 0 : listScrollOffset
                            let collapseProgress = min(1.0, max(0.0, effectiveOffset / 44.0))
                            let slideUpOffset = -min(effectiveOffset, 56.0)

                            Group {
                                if isFoldedDuo {
                                    editOrDoneControl(asFloatingGlassPill: true)
                                        .padding(.top, 24)
                                        .padding(.trailing, 14)
                                } else {
                                    HStack(spacing: 12) {
                                        editOrDoneControl(asFloatingGlassPill: true)
                                        filterMenuControl(asFloatingGlassCircle: true)
                                    }
                                    .padding(.top, 24)
                                    .padding(.trailing, 145)
                                }
                            }
                            .offset(y: slideUpOffset)
                            .scaleEffect(1.0 - collapseProgress * 0.12, anchor: .top)
                            .opacity(1.0 - collapseProgress)
                            .allowsHitTesting(collapseProgress < 0.7)
                            .ignoresSafeArea(edges: .top)
                        }
                    }
                }
            }
            .onAppear {
                if isSplitMode && store.selectedCallRecordID == nil {
                    store.selectedCallRecordID = filteredRecords.first?.id
                }
            }
            .onChange(of: isSplitMode) { _, nowSplit in
                if nowSplit && store.selectedCallRecordID == nil {
                    store.selectedCallRecordID = filteredRecords.first?.id
                }
            }
        }
        .onChange(of: navPath) { _, newPath in
            if let lastID = newPath.last {
                store.selectedCallRecordID = lastID
            }
        }
        .onChange(of: filterMode) { _, _ in
            listScrollOffset = 0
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

    @ViewBuilder
    private func callsListContent(isSplitMode: Bool, isFoldedDuo: Bool, isUnfoldedPortrait: Bool) -> some View {
        let useLargeTitle = (isFoldedDuo || isUnfoldedPortrait)
        List {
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
                    ForEach(Array(filteredRecords.enumerated()), id: \.element.id) { index, record in
                        let matchedContact = store.contact(matching: record.phoneNumber)
                        let isSplitSelected = isSplitMode && !isSelecting && activeSplitRecord?.id == record.id
                        CallRecordRow(
                            record: record,
                            matchedContact: matchedContact,
                            isSelecting: isSelecting,
                            isSelected: selectedIDs.contains(record.id),
                            isSplitMode: isSplitMode,
                            isSplitSelected: isSplitSelected,
                            onSelectInSplit: {
                                store.selectedCallRecordID = record.id
                            },
                            onToggleSelect: {
                                toggleSelection(record.id)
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
                        .listRowBackground(isSplitMode ? Color.clear : nil)
                        .listRowSeparator((index == 0 || isSplitSelected) ? .hidden : .visible, edges: .top)
                        .listRowSeparator(isSplitSelected ? .hidden : .visible, edges: .bottom)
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
                                        store.openMessageFlow(phoneNumber: record.phoneNumber, displayName: record.displayName)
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
        .navigationLinkIndicatorVisibility(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .onScrollGeometryChange(for: CGFloat.self) { geo in
            max(0, geo.contentOffset.y + geo.contentInsets.top)
        } action: { _, newOffset in
            if abs(newOffset - listScrollOffset) > 0.5 {
                listScrollOffset = newOffset
            }
        }
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .navigationTitle(filterMode.navigationTitleText)
        .navigationBarTitleDisplayMode(useLargeTitle ? .large : .inline)
            .safeAreaInset(edge: .bottom) {
                if isSelecting {
                    selectionActionBar
                }
            }
            .toolbar {
                if !isFoldedDuo && !isUnfoldedPortrait {
                    ToolbarItem(placement: .topBarLeading) {
                        editOrDoneControl(asFloatingGlassPill: false)
                    }
                }

                if !isUnfoldedPortrait {
                    ToolbarItem(placement: .topBarTrailing) {
                        filterMenuControl(asFloatingGlassCircle: false)
                    }
                }
            }
    }

    @ViewBuilder
    private func filterMenuControl(asFloatingGlassCircle: Bool) -> some View {
        Menu {
            ForEach(CallFilterMode.allCases, id: \.self) { mode in
                Button {
                    filterMode = mode
                } label: {
                    Label(mode.rawValue, systemImage: mode.symbolName)
                }
            }
        } label: {
            if asFloatingGlassCircle {
                Image(systemName: "line.3.horizontal.decrease")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(filterMode == .all ? Color.primary : Color.blue)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
                    .glassEffect(.regular.interactive(), in: .circle)
            } else {
                Image(systemName: "line.3.horizontal.decrease")
                    .foregroundStyle(filterMode == .all ? Color.primary : Color.blue)
            }
        }
        .tint(.primary)
    }

    @ViewBuilder
    private func editOrDoneControl(asFloatingGlassPill: Bool) -> some View {
        if isSelecting {
            Button {
                exitSelectionMode()
            } label: {
                if asFloatingGlassPill {
                    Text("完成")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 18)
                        .frame(height: 44)
                        .contentShape(Capsule())
                        .glassEffect(.regular.interactive(), in: .capsule)
                } else {
                    Text("完成")
                        .fontWeight(.semibold)
                }
            }
            .buttonStyle(.plain)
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
                        Label("触发模拟来电（立即）", systemImage: "phone.arrow.down.left")
                    }

                    Button {
                        store.scheduleDelayedIncomingCall(seconds: 5)
                    } label: {
                        Label("5 秒后触发锁屏 CallKit 来电", systemImage: "lock.fill")
                    }

                    Button {
                        store.simulateIncomingOTPSMS()
                    } label: {
                        Label("触发模拟银行验证码（含系统通知）", systemImage: "message.badge.filled.fill")
                    }
                }
            } label: {
                if asFloatingGlassPill {
                    Text("编辑")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Color.primary)
                        .padding(.horizontal, 18)
                        .frame(height: 44)
                        .contentShape(Capsule())
                        .glassEffect(.regular.interactive(), in: .capsule)
                } else {
                    Text("编辑")
                }
            }
            .tint(asFloatingGlassPill ? Color.primary : nil)
            .buttonStyle(.plain)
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
                                ContactAvatarView(contact: contact, size: 38)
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
    let matchedContact: PhoneContact?
    let isSelecting: Bool
    let isSelected: Bool
    var isSplitMode: Bool = false
    var isSplitSelected: Bool = false
    var onSelectInSplit: (() -> Void)? = nil
    let onToggleSelect: () -> Void
    let onCallTap: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            if isSelecting {
                Button(action: onToggleSelect) {
                    rowMainContent
                }
                .foregroundStyle(.primary)
            } else if isSplitMode {
                Button {
                    onSelectInSplit?()
                } label: {
                    rowMainContent
                }
                .buttonStyle(.plain)
            } else {
                NavigationLink(value: record.id) {
                    rowMainContent
                }
                .navigationLinkIndicatorVisibility(.hidden)
            }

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
        .background {
            if isSplitSelected {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemFill))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
            }
        }
    }

    private var rowMainContent: some View {
        HStack(spacing: 12) {
            if isSelecting {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundStyle(isSelected ? Color.blue : Color.secondary)
            }

            // 与联系人名片 100% 同步：通讯录联系人展示统一头像/首字，陌生来电展示原生 person.crop.circle.fill（iPhone 18 Pro 实测 44pt）
            if let matchedContact {
                ContactAvatarView(contact: matchedContact, size: 44)
            } else {
                ContactAvatarView(initials: "", size: 44, isUnknownCaller: true)
            }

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
        .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
        .contentShape(Rectangle())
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
