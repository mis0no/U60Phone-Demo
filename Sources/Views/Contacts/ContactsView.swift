import SwiftUI
import UIKit

private struct SharePayload: Identifiable {
    let id = UUID()
    let items: [Any]
}

struct ContactsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private static let allContactsFilterID = "all"

    @State private var navPath: [UUID] = []
    @State private var selectedFilterID: String = ContactsView.allContactsFilterID
    @State private var cachedGroupedContacts: [(String, [PhoneContact])] = []
    @State private var showingNewContactSheet: Bool = false
    @State private var sharePayload: SharePayload?
    @State private var pendingDeleteContact: PhoneContact?

    private var activeSplitContactID: UUID? {
        if let id = store.selectedContactID,
           cachedGroupedContacts.contains(where: { $0.1.contains { $0.id == id } }) {
            return id
        }
        return firstAvailableContactID
    }

    /// 真实系统账户容器列表（iCloud / Gmail / Exchange / 我的 iPhone）
    private var containerFilters: [ContactListFilter] {
        store.systemContactFilters.filter { $0.kind == .container }
    }

    /// 真实系统通讯录自定义列表（CNGroup）；未授权系统通讯录时退回演示分组
    private var groupFilters: [ContactListFilter] {
        if store.hasLoadedSystemContacts {
            return store.systemContactFilters.filter { $0.kind == .group }
        }
        let grouped = Dictionary(grouping: store.contacts, by: \.groupName)
        return grouped.keys.sorted().map { name in
            let members = Set((grouped[name] ?? []).map(\.filterMembershipKey))
            return ContactListFilter(
                id: "mock:\(name)",
                name: name,
                kind: .group,
                memberKeys: members,
                count: members.count
            )
        }
    }

    private var activeFilter: ContactListFilter? {
        guard selectedFilterID != Self.allContactsFilterID else { return nil }
        return (containerFilters + groupFilters).first(where: { $0.id == selectedFilterID })
    }

    private var navigationTitleText: String {
        activeFilter?.name ?? "通讯录"
    }

    private var firstAvailableContactID: UUID? {
        cachedGroupedContacts.first?.1.first?.id
    }

    private func rebuildGroupedContacts() {
        let filtered: [PhoneContact]
        if let active = activeFilter {
            filtered = store.contacts.filter { active.memberKeys.contains($0.filterMembershipKey) }
        } else {
            filtered = store.contacts
        }
        let grouped = Dictionary(grouping: filtered, by: \.sortKey)
        cachedGroupedContacts = grouped
            .map { key, items in (key, items.sorted { $0.name < $1.name }) }
            .sorted { lhs, rhs in
                if lhs.0 == "#" { return false }
                if rhs.0 == "#" { return true }
                return lhs.0 < rhs.0
            }

        if horizontalSizeClass == .regular {
            let stillExists = store.selectedContactID.map { id in
                cachedGroupedContacts.contains { $0.1.contains { $0.id == id } }
            } ?? false
            if !stillExists {
                store.selectedContactID = firstAvailableContactID
            }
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
            // 展开竖屏（沿长边拿起）与折叠态/直板机一致，单栏全屏展示一级通讯录列表
            let isSplitMode = (horizontalSizeClass == .regular && isLandscapeOrientation)
            let isFoldedDuo = (!isSplitMode && rootGeo.safeAreaInsets.trailing >= 44)
            let isUnfoldedPortrait = (horizontalSizeClass == .regular && !isSplitMode)
            let useLargeTitle = (isFoldedDuo || isUnfoldedPortrait)

            Group {
                if isSplitMode {
                    let leftPaneW = max(250, floor(fullW * 0.5) - rootGeo.safeAreaInsets.leading)

                    HStack(spacing: 0) {
                        NavigationStack {
                            contactsListContent(isSplitMode: true, useLargeTitle: false)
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
                            if let activeID = activeSplitContactID {
                                ContactDetailView(contactID: activeID)
                                    .id(activeID)
                            } else {
                                ContentUnavailableView(
                                    "未选择联系人",
                                    systemImage: "person.crop.circle",
                                    description: Text("选择左侧任意联系人查看完整名片。")
                                )
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    NavigationStack(path: $navPath) {
                        contactsListContent(isSplitMode: false, useLargeTitle: useLargeTitle)
                            .navigationDestination(for: UUID.self) { contactID in
                                ContactDetailView(contactID: contactID)
                            }
                    }
                }
            }
            .onAppear {
                if cachedGroupedContacts.isEmpty {
                    rebuildGroupedContacts()
                }
                if isSplitMode && store.selectedContactID == nil {
                    store.selectedContactID = firstAvailableContactID
                }
            }
            .onChange(of: isSplitMode) { _, nowSplit in
                if nowSplit && store.selectedContactID == nil {
                    store.selectedContactID = firstAvailableContactID
                }
            }
        }
        .onChange(of: navPath) { _, newPath in
            if let lastID = newPath.last {
                store.selectedContactID = lastID
            }
        }
        .onChange(of: store.contactsRevision) { _, _ in
            if selectedFilterID != Self.allContactsFilterID && activeFilter == nil {
                selectedFilterID = Self.allContactsFilterID
            }
            rebuildGroupedContacts()
        }
        .onChange(of: selectedFilterID) { _, _ in
            rebuildGroupedContacts()
        }
        .sheet(isPresented: $showingNewContactSheet) {
            SystemNewContactSheet { created in
                showingNewContactSheet = false
                if let created {
                    store.addContact(created)
                    Task {
                        await store.syncSystemContacts()
                    }
                }
            }
            .ignoresSafeArea()
        }
        .sheet(item: $sharePayload) { payload in
            NativeShareSheet(items: payload.items)
                .presentationDetents([.medium, .large])
        }
        .confirmationDialog(
            "从系统通讯录删除「\(pendingDeleteContact?.name ?? "")」？",
            isPresented: Binding(
                get: { pendingDeleteContact != nil },
                set: { if !$0 { pendingDeleteContact = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("删除联系人", role: .destructive) {
                if let target = pendingDeleteContact {
                    if store.selectedContactID == target.id {
                        store.selectedContactID = nil
                    }
                    navPath.removeAll { $0 == target.id }
                    store.deleteContact(target.id)
                }
                pendingDeleteContact = nil
            }
            Button("取消", role: .cancel) {
                pendingDeleteContact = nil
            }
        } message: {
            Text("此操作会同步删除 iPhone 系统通讯录中的对应联系人。")
        }
    }

    @ViewBuilder
    private func contactsListContent(isSplitMode: Bool, useLargeTitle: Bool) -> some View {
        List {
            if cachedGroupedContacts.isEmpty {
                ContentUnavailableView(
                    "暂无联系人",
                    systemImage: "person.2.slash",
                    description: Text("当前筛选列表中没有包含电话号码的联系人。")
                )
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }

            ForEach(cachedGroupedContacts, id: \.0) { letter, items in
                Section {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, contact in
                        let isLast = index == items.count - 1
                        let isSplitSelected = isSplitMode && activeSplitContactID == contact.id
                        let nextIsSplitSelected = isSplitMode && !isLast && activeSplitContactID == items[index + 1].id
                        Group {
                            if isSplitMode {
                                Button {
                                    store.selectedContactID = contact.id
                                } label: {
                                    contactRowContent(
                                        contact: contact,
                                        isFirst: index == 0,
                                        isLast: isLast,
                                        isSplitSelected: isSplitSelected,
                                        nextIsSplitSelected: nextIsSplitSelected
                                    )
                                }
                                .buttonStyle(.plain)
                            } else {
                                NavigationLink(value: contact.id) {
                                    contactRowContent(
                                        contact: contact,
                                        isFirst: index == 0,
                                        isLast: isLast,
                                        isSplitSelected: false,
                                        nextIsSplitSelected: false
                                    )
                                }
                                .navigationLinkIndicatorVisibility(.hidden)
                            }
                        }
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(isSplitMode ? Color.clear : nil)
                        .listRowSeparator(.hidden)
                            .contextMenu {
                                Section {
                                    Button {
                                        store.openMessageFlow(phoneNumber: contact.phoneNumber, displayName: contact.name)
                                    } label: {
                                        Label("信息", systemImage: "message")
                                    }

                                    Button {
                                        store.startOutgoingCall(
                                            name: contact.name,
                                            number: contact.phoneNumber,
                                            region: contact.region
                                        )
                                    } label: {
                                        Label("呼叫", systemImage: "phone")
                                    }

                                    Button {
                                        composeEmail(for: contact)
                                    } label: {
                                        Label("邮件", systemImage: "envelope")
                                    }
                                }

                                Section {
                                    Button {
                                        let phones = contact.allPhoneNumbers.map { "\($0.label): \($0.number)" }.joined(separator: "\n")
                                        UIPasteboard.general.string = "\(contact.name)\n\(phones)"
                                        Haptics.success()
                                        store.showToast("已复制「\(contact.name)」联系方式", symbol: "doc.on.doc")
                                    } label: {
                                        Label("复制", systemImage: "doc.on.doc")
                                    }

                                    Button {
                                        if let vcardURL = SystemContactsLoader.shared.exportVCardFile(
                                            systemIdentifier: contact.systemIdentifier,
                                            fallbackName: contact.name,
                                            fallbackPhones: contact.allPhoneNumbers
                                        ) {
                                            sharePayload = SharePayload(items: [vcardURL])
                                        } else {
                                            let phones = contact.allPhoneNumbers.map { "\($0.label): \($0.number)" }.joined(separator: "\n")
                                            sharePayload = SharePayload(items: ["\(contact.name)\n\(phones)"])
                                        }
                                    } label: {
                                        Label("共享", systemImage: "square.and.arrow.up")
                                    }
                                }

                                Section {
                                    Button {
                                        store.setAsMyCard(contact.id)
                                    } label: {
                                        Label("设为我的名片", systemImage: "person.crop.circle")
                                    }
                                }

                                Section {
                                    Button(role: .destructive) {
                                        pendingDeleteContact = contact
                                    } label: {
                                        Label("删除联系人", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    } header: {
                        Text(letter)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .textCase(nil)
                    }
                    .sectionIndexLabel(Text(letter))
                }
            }
        .listStyle(.plain)
        .listSectionIndexVisibility(.visible)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .navigationTitle(navigationTitleText)
        .navigationBarTitleDisplayMode(useLargeTitle ? .large : .inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Section {
                            Button {
                                selectedFilterID = Self.allContactsFilterID
                            } label: {
                                if selectedFilterID == Self.allContactsFilterID {
                                    Label("所有联系人 (\(store.contacts.count))", systemImage: "checkmark")
                                } else {
                                    Text("所有联系人 (\(store.contacts.count))")
                                }
                            }
                        }

                        if !containerFilters.isEmpty {
                            Section("账户") {
                                ForEach(containerFilters) { filter in
                                    Button {
                                        selectedFilterID = filter.id
                                    } label: {
                                        if selectedFilterID == filter.id {
                                            Label("\(filter.name) (\(filter.count))", systemImage: "checkmark")
                                        } else {
                                            Text("\(filter.name) (\(filter.count))")
                                        }
                                    }
                                }
                            }
                        }

                        if !groupFilters.isEmpty {
                            Section("列表") {
                                ForEach(groupFilters) { filter in
                                    Button {
                                        selectedFilterID = filter.id
                                    } label: {
                                        if selectedFilterID == filter.id {
                                            Label("\(filter.name) (\(filter.count))", systemImage: "checkmark")
                                        } else {
                                            Text("\(filter.name) (\(filter.count))")
                                        }
                                    }
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease")
                            .foregroundStyle(selectedFilterID == Self.allContactsFilterID ? Color.primary : Color.blue)
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingNewContactSheet = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 20, weight: .regular))
                    }
                }
            }
    }

    /// 严格复刻原生通讯录行高、选中高亮胶囊与三段式分割线规则：
    /// - 行高：45pt 头像 + 上下各 16pt 内边距 = 77pt（与原生实测 77.1pt 一致）；
    /// - 选中态：覆盖整行的圆角半透明亮灰胶囊（Color.secondarySystemFill，跟随日夜切换，文字保持 .primary）；
    /// - 分割线：首字母下首行顶边贯穿左右（20pt -> 24pt，随列表滚动不闪烁），同首字母联系人之间让出左侧头像从文字起始（83pt -> 24pt），末行无底线。
    private func contactRowContent(
        contact: PhoneContact,
        isFirst: Bool,
        isLast: Bool,
        isSplitSelected: Bool,
        nextIsSplitSelected: Bool
    ) -> some View {
        VStack(spacing: 0) {
            if isFirst && !isSplitSelected {
                Rectangle()
                    .fill(Color(uiColor: .separator).opacity(0.6))
                    .frame(height: 0.5)
                    .padding(.leading, 20)
                    .padding(.trailing, 24)
            }

            HStack(spacing: 18) {
                ContactAvatarView(contact: contact, size: 45)
                Text(contact.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer()
            }
            .padding(.leading, 20)
            .padding(.trailing, 28)
            .padding(.vertical, 16)

            if !isLast && !isSplitSelected && !nextIsSplitSelected {
                Rectangle()
                    .fill(Color(uiColor: .separator).opacity(0.6))
                    .frame(height: 0.5)
                    .padding(.leading, 83)
                    .padding(.trailing, 24)
            }
        }
        .background {
            if isSplitSelected {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemFill))
                    .padding(.leading, 12)
                    .padding(.trailing, 22)
                    .padding(.vertical, 2)
            }
        }
        .contentShape(Rectangle())
    }

    private func composeEmail(for contact: PhoneContact) {
        if let email = contact.email, !email.isEmpty, let url = URL(string: "mailto:\(email)") {
            openURL(url)
            store.showToast("正在打开邮件给 \(email)", symbol: "envelope")
        } else {
            store.showToast("「\(contact.name)」暂未记录邮箱地址", symbol: "envelope")
        }
    }
}
