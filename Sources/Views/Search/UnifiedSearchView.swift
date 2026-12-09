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

                // 通话结果区（整行原生按压高亮 + 右侧独立圆形蓝色电话按钮）
                if !displayedCalls.isEmpty {
                    Section {
                        ForEach(displayedCalls) { record in
                            HStack(spacing: 0) {
                                Button {
                                    selectedCallRecord = record
                                } label: {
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
                                    }
                                    .padding(.leading, 16)
                                    .padding(.trailing, 10)
                                    .padding(.vertical, 9)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(NativeRowPressStyle())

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
                                .buttonStyle(.borderless)
                                .padding(.trailing, 16)
                            }
                            .listRowInsets(EdgeInsets())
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

                // 信息结果区（整行原生按压高亮）
                if !displayedConversations.isEmpty {
                    Section {
                        ForEach(displayedConversations) { conv in
                            HStack(spacing: 0) {
                                Button {
                                    store.markConversationRead(conv.id)
                                    selectedConversationID = conv.id
                                } label: {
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
                                    }
                                    .padding(.leading, 16)
                                    .padding(.trailing, conv.latestVerificationCode != nil ? 10 : 16)
                                    .padding(.vertical, 9)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(NativeRowPressStyle())

                                if let code = conv.latestVerificationCode {
                                    Button("复制") {
                                        store.copyVerificationCode(code, sender: conv.senderName)
                                    }
                                    .font(.caption.weight(.semibold))
                                    .buttonStyle(.glass)
                                    .padding(.trailing, 16)
                                }
                            }
                            .listRowInsets(EdgeInsets())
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

                // 通讯录结果区（整行原生按压高亮 + 右侧独立圆形蓝色电话按钮）
                if !displayedContacts.isEmpty {
                    Section {
                        ForEach(displayedContacts) { contact in
                            HStack(spacing: 0) {
                                Button {
                                    selectedContact = contact
                                } label: {
                                    HStack(spacing: 12) {
                                        ContactAvatarView(
                                            initials: contact.avatarInitials,
                                            symbol: contact.avatarSymbol,
                                            style: contact.avatarHue,
                                            size: 36
                                        )
                                        Text(contact.name)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(.primary)
                                        Spacer()
                                    }
                                    .padding(.leading, 16)
                                    .padding(.trailing, 10)
                                    .padding(.vertical, 9)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(NativeRowPressStyle())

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
                                .buttonStyle(.borderless)
                                .padding(.trailing, 16)
                            }
                            .listRowInsets(EdgeInsets())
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
            .scrollEdgeEffectStyle(.soft, for: .top)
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
