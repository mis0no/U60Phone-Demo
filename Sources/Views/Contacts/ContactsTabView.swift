import SwiftUI
import Contacts

struct ContactsTabView: View {
    @Environment(VoxoraStore.self) private var store
    @State private var searchText: String = ""
    @State private var showingNewContact = false

    private var filteredContacts: [DirectoryContact] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return store.contacts }
        return store.contacts.filter { contact in
            contact.fullName.localizedCaseInsensitiveContains(q) ||
            contact.phoneNumbers.contains { $0.number.localizedCaseInsensitiveContains(q) }
        }
    }

    private var grouped: [(String, [DirectoryContact])] {
        let dict = Dictionary(grouping: filteredContacts, by: \.sortSectionKey)
        return dict.map { ($0.key, $0.value.sorted { $0.fullName < $1.fullName }) }
            .sorted { lhs, rhs in
                if lhs.0 == "#" { return false }
                if rhs.0 == "#" { return true }
                return lhs.0 < rhs.0
            }
    }

    var body: some View {
        NavigationStack {
            List {
                if SystemContactsService.shared.authorizationStatus() != .authorized &&
                    SystemContactsService.shared.authorizationStatus() != .limited {
                    Section {
                        HStack(spacing: 12) {
                            Image(systemName: "person.crop.circle.badge.exclamationmark")
                                .foregroundStyle(.blue)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("读取系统通讯录")
                                    .font(.subheadline.weight(.semibold))
                                Text("当前展示本地评估联系人，授权后可同步 iPhone 通讯录。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("授权") {
                                Task { await store.refreshContacts() }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }

                ForEach(grouped, id: \.0) { letter, items in
                    Section(header: Text(letter)) {
                        ForEach(items) { contact in
                            NavigationLink(value: contact) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(contact.fullName)
                                        .font(.body.weight(.medium))
                                    if let org = contact.organization {
                                        Text(org)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                    .sectionIndexLabel(Text(letter))
                }
            }
            .listStyle(.plain)
            .listSectionIndexVisibility(.visible)
            .searchable(text: $searchText, prompt: "搜索姓名或号码")
            .navigationTitle("联系人")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingNewContact = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .navigationDestination(for: DirectoryContact.self) { contact in
                ContactCardView(contact: contact)
            }
            .sheet(isPresented: $showingNewContact) {
                VoxoraSystemNewContactSheet {
                    showingNewContact = false
                    Task { await store.refreshContacts() }
                }
            }
        }
    }
}

private struct ContactCardView: View {
    @Environment(VoxoraStore.self) private var store
    let contact: DirectoryContact

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(contact.fullName)
                        .font(.system(size: 30, weight: .bold))
                    if let org = contact.organization {
                        Text(org)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 6)
            }

            Section("电话号码（可按默认卡或指定 SIM 呼叫）") {
                ForEach(contact.phoneNumbers) { entry in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.label)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(entry.number)
                                .font(.body.monospacedDigit())
                        }
                        Spacer()

                        Button {
                            store.placeCall(to: entry.number, contactName: contact.fullName)
                        } label: {
                            Image(systemName: "phone.fill")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Menu {
                            ForEach(store.allAvailableSIMLines, id: \.line.id) { pair in
                                Button {
                                    store.placeCall(
                                        to: entry.number,
                                        contactName: contact.fullName,
                                        explicitGatewayID: pair.gateway.id,
                                        explicitSIMLineID: pair.line.id
                                    )
                                } label: {
                                    Text("用 \(pair.line.shortDisplayLabel)（\(pair.gateway.reportedSystemName)）呼叫")
                                }
                            }
                        } label: {
                            Image(systemName: "simcard")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }

            Section("快捷短信") {
                Button {
                    guard !contact.primaryNumber.isEmpty else { return }
                    store.selectedTab = .messages
                    _ = store.sendSMS(to: contact.primaryNumber, text: "你好，这是通过 VOXORA 发出的消息。")
                } label: {
                    Label("使用默认短信卡发送消息", systemImage: "message.fill")
                }
            }
        }
        .navigationTitle("联系人详情")
        .navigationBarTitleDisplayMode(.inline)
    }
}
