import SwiftUI
import UIKit

private struct SharePayload: Identifiable {
    let id = UUID()
    let text: String
}

struct ContactsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openURL) private var openURL

    @State private var selectedContact: PhoneContact?
    @State private var selectedGroup: String = "所有联系人"
    @State private var showingNewContactSheet: Bool = false
    @State private var sharePayload: SharePayload?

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
                // 已按要求取消「我的名片」行，直接从第一个首字母联系人开始展示
                // 严格对齐原生通讯录 3 条分隔线规则 + 右侧原生 A-Z 索引 + 全功能长按扩展菜单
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
                                        imageData: contact.avatarImageData,
                                        style: contact.avatarHue,
                                        size: 40,
                                        roundedSquare: contact.avatarImageData != nil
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
                            // 严格复刻参考图 1 通讯录长按扩展菜单（除 Ask Siri 外全部保留并实装功能）
                            .contextMenu {
                                Section {
                                    Button {
                                        _ = store.startOrOpenConversation(recipient: contact.phoneNumber, initialText: "")
                                        store.selectedTab = .messages
                                        store.showToast("已打开与「\(contact.name)」的信息", symbol: "message.fill")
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
                                        let phones = contact.allPhoneNumbers.map { "\($0.label): \($0.number)" }.joined(separator: "\n")
                                        sharePayload = SharePayload(text: "\(contact.name)\n\(phones)")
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
                                        store.deleteContact(contact.id)
                                    } label: {
                                        Label("删除联系人", systemImage: "trash")
                                    }
                                }
                            }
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
            .sheet(item: $sharePayload) { payload in
                NativeShareSheet(items: [payload.text])
                    .presentationDetents([.medium, .large])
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
