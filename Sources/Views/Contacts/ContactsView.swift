import SwiftUI

struct ContactsView: View {
    @Environment(AppStore.self) private var store
    @State private var selectedContact: PhoneContact?

    private var groupedContacts: [(String, [PhoneContact])] {
        let grouped = Dictionary(grouping: store.contacts, by: \.sortKey)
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
                // 我的名片（家中 U60 Pro 联通卡）
                Section {
                    Button {
                        store.showingDeviceSheet = true
                    } label: {
                        HStack(spacing: 14) {
                            ContactAvatarView(
                                initials: "我",
                                symbol: "simcard.fill",
                                style: .green,
                                size: 58
                            )

                            VStack(alignment: .leading, spacing: 3) {
                                Text("我的中国联通号")
                                    .font(.title3.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text(store.gateway.localNumber)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(Color.green)
                                        .frame(width: 6, height: 6)
                                    Text("U60 Pro 在线 · 香港阿里云 \(store.gateway.relayLatencyMs)ms")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }

                // 分字母联系人列表
                ForEach(groupedContacts, id: \.0) { letter, items in
                    Section(header: Text(letter)) {
                        ForEach(items) { contact in
                            Button {
                                selectedContact = contact
                            } label: {
                                HStack(spacing: 12) {
                                    ContactAvatarView(
                                        initials: contact.avatarInitials,
                                        symbol: contact.avatarSymbol,
                                        style: contact.avatarHue,
                                        size: 38
                                    )
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(contact.name)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(.primary)
                                        if let company = contact.company {
                                            Text(company)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    if contact.isFavorite {
                                        Image(systemName: "star.fill")
                                            .font(.caption)
                                            .foregroundStyle(.yellow)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("通讯录")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    GatewayStatusPillButton(
                        latencyMs: store.gateway.relayLatencyMs,
                        imsRegistered: store.gateway.imsRegistered
                    ) {
                        store.showingDeviceSheet = true
                    }
                }
            }
            .navigationDestination(item: $selectedContact) { contact in
                ContactDetailView(contactID: contact.id)
            }
        }
    }
}
