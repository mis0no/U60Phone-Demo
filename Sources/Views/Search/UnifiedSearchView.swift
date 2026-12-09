import SwiftUI

struct UnifiedSearchView: View {
    @Environment(AppStore.self) private var store
    @State private var selectedConversationID: UUID?
    @State private var selectedContactID: UUID?
    @State private var selectedCallRecord: CallRecord?

    private var query: String {
        store.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var matchedContacts: [PhoneContact] {
        guard !query.isEmpty else { return [] }
        return store.contacts.filter {
            $0.name.localizedCaseInsensitiveContains(query)
                || $0.phoneNumber.localizedCaseInsensitiveContains(query)
                || ($0.company?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    private var matchedCalls: [CallRecord] {
        guard !query.isEmpty else { return [] }
        return store.callRecords.filter {
            $0.displayName.localizedCaseInsensitiveContains(query)
                || $0.phoneNumber.localizedCaseInsensitiveContains(query)
                || ($0.aiSummary?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    private var matchedConversations: [SMSConversation] {
        guard !query.isEmpty else { return [] }
        return store.conversations.filter { conv in
            conv.senderName.localizedCaseInsensitiveContains(query)
                || conv.phoneNumber.localizedCaseInsensitiveContains(query)
                || conv.messages.contains(where: { $0.text.localizedCaseInsensitiveContains(query) })
        }
    }

    var body: some View {
        @Bindable var bindableStore = store

        NavigationStack {
            List {
                if query.isEmpty {
                    // 空搜索时的快捷入口：近期验证码 + 常用联系人
                    if let otp = store.latestOTPItem {
                        Section("最近验证码") {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(otp.sender)
                                        .font(.subheadline.weight(.semibold))
                                    Text("验证码 \(otp.code)")
                                        .font(.title3.weight(.bold).monospacedDigit())
                                        .foregroundStyle(.green)
                                }
                                Spacer()
                                Button("复制") {
                                    store.copyVerificationCode(otp.code, sender: otp.sender)
                                }
                                .buttonStyle(.glassProminent)
                                .tint(.green)
                            }
                        }
                    }

                    Section("快捷呼叫") {
                        ForEach(store.favoriteContacts) { contact in
                            Button {
                                store.startOutgoingCall(
                                    name: contact.name,
                                    number: contact.phoneNumber,
                                    region: contact.region
                                )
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
                                        Text(contact.phoneNumber)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "phone.fill")
                                        .foregroundStyle(.green)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else {
                    if matchedContacts.isEmpty && matchedCalls.isEmpty && matchedConversations.isEmpty {
                        ContentUnavailableView.search(text: query)
                    }

                    if !matchedContacts.isEmpty {
                        Section("通讯录") {
                            ForEach(matchedContacts) { contact in
                                Button {
                                    selectedContactID = contact.id
                                } label: {
                                    HStack(spacing: 12) {
                                        ContactAvatarView(
                                            initials: contact.avatarInitials,
                                            symbol: contact.avatarSymbol,
                                            style: contact.avatarHue,
                                            size: 36
                                        )
                                        VStack(alignment: .leading) {
                                            Text(contact.name).foregroundStyle(.primary)
                                            Text(contact.phoneNumber).font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if !matchedConversations.isEmpty {
                        Section("短信与验证码") {
                            ForEach(matchedConversations) { conv in
                                Button {
                                    selectedConversationID = conv.id
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(conv.senderName)
                                            .font(.body.weight(.semibold))
                                            .foregroundStyle(.primary)
                                        Text(conv.lastMessage?.text ?? "")
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if !matchedCalls.isEmpty {
                        Section("通话记录与转写") {
                            ForEach(matchedCalls) { record in
                                Button {
                                    selectedCallRecord = record
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(record.displayName)
                                                .font(.body.weight(.medium))
                                                .foregroundStyle(.primary)
                                            Text(record.aiSummary ?? record.phoneNumber)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(2)
                                        }
                                        Spacer()
                                        Text(NativeTimeFormatter.shortLabel(for: record.date))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("搜索")
            .navigationDestination(item: $selectedConversationID) { convID in
                ConversationDetailView(conversationID: convID)
            }
            .navigationDestination(item: $selectedContactID) { contactID in
                ContactDetailView(contactID: contactID)
            }
            .navigationDestination(item: $selectedCallRecord) { record in
                CallDetailView(record: record)
            }
        }
        .searchable(
            text: $bindableStore.searchText,
            prompt: "搜索通话、短信、验证码或联系人"
        )
    }
}
