import SwiftUI
import UIKit

private struct SharePayload: Identifiable {
    let id = UUID()
    let items: [Any]
}

struct ContactsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openURL) private var openURL

    private static let allContactsFilterID = "all"

    @State private var navPath: [UUID] = []
    @State private var selectedFilterID: String = ContactsView.allContactsFilterID
    @State private var cachedGroupedContacts: [(String, [PhoneContact])] = []
    @State private var showingNewContactSheet: Bool = false
    @State private var sharePayload: SharePayload?
    @State private var pendingDeleteContact: PhoneContact?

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
    }

    var body: some View {
        NavigationStack(path: $navPath) {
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

                // 使用轻量化 UUID 导航栈 + 缓存分组结果，左边缘右滑返回时零重排、零图片重解码，保持 120fps 丝滑
                ForEach(cachedGroupedContacts, id: \.0) { letter, items in
                    Section {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, contact in
                            let isLast = index == items.count - 1
                            let isRowSelected = navPath.last == contact.id
                            NavigationLink(value: contact.id) {
                                VStack(spacing: 0) {
                                    // 规则 1（静态）：仅每个首字母分组的第一行顶部渲染通栏横线，滑动时随首行滚走，彻底消除悬浮 header 横线闪烁
                                    if index == 0 {
                                        Divider()
                                    }

                                    HStack(spacing: 18) {
                                        ContactAvatarView(contact: contact, size: 45)
                                        Text(contact.name)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                            // 规则 2：同字母下联系人之间的分隔线从文字左缘开始，让出左侧头像
                                            .alignmentGuide(.listRowSeparatorLeading) { dimensions in
                                                dimensions[.leading]
                                            }
                                        Spacer()
                                    }
                                    .padding(.vertical, 16)
                                }
                            }
                            .navigationLinkIndicatorVisibility(.hidden)
                            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                            .listRowBackground(isRowSelected ? Color(uiColor: .systemFill) : Color.clear)
                            .animation(.easeOut(duration: 0.28), value: isRowSelected)
                            // 规则 3：每组最后一个联系人到下一个首字母之间无横线
                            .listRowSeparator(.hidden, edges: .top)
                            .listRowSeparator(isLast ? .hidden : .visible, edges: .bottom)
                            // 严格复刻参考图 1 通讯录长按扩展菜单（除 Ask Siri 外全部保留并实装功能）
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
                        // 悬浮首字母仅保留文字本身，无横线（杜绝快速滑动时的横线闪烁），精确对齐 iPhone 18 Pro 分组高度
                        Text(letter)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .textCase(nil)
                            .padding(.top, 10)
                            .padding(.bottom, 4)
                    }
                    .sectionIndexLabel(Text(letter))
                }
            }
            .listStyle(.plain)
            .listSectionIndexVisibility(.visible)
            .navigationLinkIndicatorVisibility(.hidden)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .navigationTitle(navigationTitleText)
            .navigationBarTitleDisplayMode(.inline)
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
            .navigationDestination(for: UUID.self) { contactID in
                ContactDetailView(contactID: contactID)
            }
            .onAppear {
                if cachedGroupedContacts.isEmpty {
                    rebuildGroupedContacts()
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
