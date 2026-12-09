import SwiftUI

struct ContactsView: View {
    @Environment(AppStore.self) private var store
    @State private var selectedContact: PhoneContact?
    @State private var selectedGroup: String = "所有联系人"
    @State private var showingNewContactSheet: Bool = false

    private var availableGroups: [String] {
        var groups = ["所有联系人", "iCloud", "家人", "工作", "官方服务号"]
        for c in store.contacts where !groups.contains(c.groupName) {
            groups.append(c.groupName)
        }
        return groups
    }

    private var filteredContacts: [PhoneContact] {
        if selectedGroup == "所有联系人" || selectedGroup == "iCloud" {
            return store.contacts
        }
        return store.contacts.filter { $0.groupName == selectedGroup }
    }

    private var groupedContacts: [(String, [PhoneContact])] {
        let grouped = Dictionary(grouping: filteredContacts, by: \.sortKey)
        return grouped
            .map { key, items in (key, items.sorted { $0.name < $1.name }) }
            .sorted { lhs, rhs in
                if lhs.0 == "#" { return false }
                if rhs.0 == "#" { return true }
                return lhs.0 < rhs.0
            }
    }

    var body: some View {
        NavigationStack {
            List {
                // 我的名片（严格对齐系统通讯录顶部样式：无右箭头、整行原生按压高亮）
                Section {
                    Button {
                        store.showingDeviceSheet = true
                    } label: {
                        HStack(spacing: 14) {
                            ContactAvatarView(
                                initials: "我",
                                symbol: "simcard.fill",
                                style: .green,
                                size: 52
                            )

                            VStack(alignment: .leading, spacing: 2) {
                                Text("我的联通主卡")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text("我的名片")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .foregroundStyle(.primary)
                }
                .listSectionSeparator(.hidden, edges: .top)

                // 按首字母分组列表：仅展示头像 + 姓名，无副标题、无右侧箭头、原生整行按压高亮 + 右侧 A-Z 快速索引
                ForEach(groupedContacts, id: \.0) { letter, items in
                    Section {
                        ForEach(items) { contact in
                            Button {
                                selectedContact = contact
                            } label: {
                                HStack(spacing: 14) {
                                    ContactAvatarView(
                                        initials: contact.avatarInitials,
                                        symbol: contact.avatarSymbol,
                                        style: contact.avatarHue,
                                        size: 40
                                    )
                                    Text(contact.name)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Spacer()
                                }
                                .padding(.vertical, 3)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .foregroundStyle(.primary)
                        }
                    } header: {
                        Text(letter)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .sectionIndexLabel(Text(letter))
                }
            }
            .listStyle(.plain)
            .listSectionIndexVisibility(.visible)
            .navigationTitle(selectedGroup == "所有联系人" ? "通讯录" : selectedGroup)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // 左上角：系统通讯录分组筛选按钮
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Section("通讯录分类") {
                            ForEach(availableGroups, id: \.self) { group in
                                Button {
                                    selectedGroup = group
                                } label: {
                                    if selectedGroup == group {
                                        Label(group, systemImage: "checkmark")
                                    } else {
                                        Text(group)
                                    }
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease")
                            .foregroundStyle(selectedGroup == "所有联系人" ? Color.primary : Color.blue)
                    }
                }

                // 右上角：大号 + 按钮，点击唤起系统原生新建联系人页（保存写入系统通讯录）
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingNewContactSheet = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 20, weight: .regular))
                    }
                }
            }
            .navigationDestination(item: $selectedContact) { contact in
                ContactDetailView(contact: contact)
            }
            .sheet(isPresented: $showingNewContactSheet) {
                SystemNewContactSheet { created in
                    showingNewContactSheet = false
                    if let created {
                        store.addContact(created)
                    }
                }
                .ignoresSafeArea()
            }
        }
    }
}
