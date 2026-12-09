import SwiftUI

struct UnifiedSearchView: View {
    @Environment(AppStore.self) private var store
    @State private var selectedConversationID: UUID?
    @State private var selectedContact: PhoneContact?
    @State private var selectedCallRecord: CallRecord?

    private var query: String {
        store.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var displayedCalls: [CallRecord] {
        if query.isEmpty {
            return Array(store.callRecords.prefix(5))
        }
        return store.callRecords.filter {
            $0.displayName.localizedCaseInsensitiveContains(query)
                || $0.phoneNumber.localizedCaseInsensitiveContains(query)
                || $0.region.localizedCaseInsensitiveContains(query)
                || ($0.aiSummary?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    private var displayedConversations: [SMSConversation] {
        if query.isEmpty {
            return Array(store.conversations.prefix(4))
        }
        return store.conversations.filter { conv in
            conv.senderName.localizedCaseInsensitiveContains(query)
                || conv.phoneNumber.localizedCaseInsensitiveContains(query)
                || conv.messages.contains(where: { $0.text.localizedCaseInsensitiveContains(query) })
        }
    }

    private var displayedContacts: [PhoneContact] {
        if query.isEmpty {
            return Array(store.favoriteContacts.prefix(4))
        }
        return store.contacts.filter {
            $0.name.localizedCaseInsensitiveContains(query)
                || $0.phoneNumber.localizedCaseInsensitiveContains(query)
                || ($0.company?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if !query.isEmpty && displayedCalls.isEmpty && displayedConversations.isEmpty && displayedContacts.isEmpty {
                    ContentUnavailableView.search(text: query)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }

                // 对齐参考图 4：直接展示「通话」结果区（带右侧圆形蓝色电话按钮）
                if !displayedCalls.isEmpty {
                    Section {
                        ForEach(displayedCalls) { record in
                            HStack(spacing: 12) {
                                ContactAvatarView(
                                    initials: record.avatarInitials,
                                    symbol: record.avatarSymbol,
                                    style: record.avatarHue,
                                    size: 38
                                )
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(record.displayName)
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(record.direction == .missed ? .red : .primary)
                                        .lineLimit(1)
                                    Text(record.region)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 8)
                                Text(NativeTimeFormatter.shortLabel(for: record.date))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Button {
                                    store.startOutgoingCall(
                                        name: record.displayName,
                                        number: record.phoneNumber,
                                        region: record.region
                                    )
                                } label: {
                                    Image(systemName: "phone.fill")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(.blue)
                                        .frame(width: 34, height: 34)
                                        .background(Color(uiColor: .secondarySystemFill), in: Circle())
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.vertical, 2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                selectedCallRecord = record
                            }
                        }
                    } header: {
                        HStack {
                            Text("通话")
                                .font(.title3.weight(.bold))
                                .foregroundStyle(.primary)
                                .textCase(nil)
                            Spacer()
                            Button("查看全部") {
                                store.selectedTab = .calls
                            }
                            .font(.subheadline)
                            .textCase(nil)
                        }
                    }
                }

                // 短信与验证码结果区
                if !displayedConversations.isEmpty {
                    Section {
                        ForEach(displayedConversations) { conv in
                            HStack(spacing: 12) {
                                ContactAvatarView(
                                    initials: conv.avatarInitials,
                                    symbol: conv.avatarSymbol,
                                    style: conv.avatarHue,
                                    size: 38
                                )
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text(conv.senderName)
                                            .font(.body.weight(.semibold))
                                            .foregroundStyle(.primary)
                                        Spacer()
                                        if let date = conv.lastMessage?.date {
                                            Text(NativeTimeFormatter.shortLabel(for: date))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Text(conv.lastMessage?.text ?? "")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                if let code = conv.latestVerificationCode {
                                    Button("复制") {
                                        store.copyVerificationCode(code, sender: conv.senderName)
                                    }
                                    .font(.caption.weight(.semibold))
                                    .buttonStyle(.glass)
                                }
                            }
                            .padding(.vertical, 2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                store.markConversationRead(conv.id)
                                selectedConversationID = conv.id
                            }
                        }
                    } header: {
                        HStack {
                            Text("信息")
                                .font(.title3.weight(.bold))
                                .foregroundStyle(.primary)
                                .textCase(nil)
                            Spacer()
                            Button("查看全部") {
                                store.selectedTab = .messages
                            }
                            .font(.subheadline)
                            .textCase(nil)
                        }
                    }
                }

                // 通讯录结果区
                if !displayedContacts.isEmpty {
                    Section {
                        ForEach(displayedContacts) { contact in
                            HStack(spacing: 12) {
                                ContactAvatarView(
                                    initials: contact.avatarInitials,
                                    symbol: contact.avatarSymbol,
                                    style: contact.avatarHue,
                                    size: 36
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
                                Button {
                                    store.startOutgoingCall(
                                        name: contact.name,
                                        number: contact.phoneNumber,
                                        region: contact.region
                                    )
                                } label: {
                                    Image(systemName: "phone.fill")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(.blue)
                                        .frame(width: 34, height: 34)
                                        .background(Color(uiColor: .secondarySystemFill), in: Circle())
                                }
                                .buttonStyle(.plain)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                selectedContact = contact
                            }
                        }
                    } header: {
                        HStack {
                            Text("通讯录")
                                .font(.title3.weight(.bold))
                                .foregroundStyle(.primary)
                                .textCase(nil)
                            Spacer()
                            Button("查看全部") {
                                store.selectedTab = .contacts
                            }
                            .font(.subheadline)
                            .textCase(nil)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollDismissesKeyboard(.interactively)
            // 不展示独立空白大标题「搜索」页，保持与参考图 4 一致的沉浸列表体验
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $selectedConversationID) { convID in
                ConversationDetailView(conversationID: convID)
            }
            .navigationDestination(item: $selectedContact) { contact in
                ContactDetailView(contact: contact)
            }
            .navigationDestination(item: $selectedCallRecord) { record in
                CallDetailView(record: record)
            }
        }
    }
}
