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
                // 我的名片（无右箭头、无底部分隔线、整行原生按压高亮）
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
                    .listRowSeparator(.hidden)
                }

                // 严格对齐原生通讯录 3 条分隔线规则 + 右侧原生 A-Z 索引
                ForEach(groupedContacts, id: \.0) { letter, items in
                    Section {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, contact in
                            let isLast = index == items.count - 1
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
                                        // 规则 2：同字母下联系人之间的分隔线从文字左缘开始，让出左侧头像
                                        .alignmentGuide(.listRowSeparatorLeading) { dimensions in
                                            dimensions[.leading]
                                        }
                                    Spacer()
                                }
                                .padding(.vertical, 3)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .foregroundStyle(.primary)
                            // 规则 3：每组最后一个联系人到下一个首字母之间无横线
                            .listRowSeparator(.hidden, edges: .top)
                            .listRowSeparator(isLast ? .hidden : .visible, edges: .bottom)
                        }
                    } header: {
                        // 规则 1：仅每个首字母分类下方呈现左右贯穿的分隔线
                        VStack(alignment: .leading, spacing: 6) {
                            Text(letter)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .textCase(nil)
                            Divider()
                        }
                        .padding(.top, 4)
                    }
                    .sectionIndexLabel(Text(letter))
                }
            }
            .listStyle(.plain)
            .listSectionIndexVisibility(.visible)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .navigationTitle(selectedGroup == "所有联系人" ? "通讯录" : selectedGroup)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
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
