import SwiftUI

struct UnifiedSearchView: View {
    @Environment(AppStore.self) private var store
    @FocusState private var isSearchFocused: Bool
    let onCancelSearch: () -> Void

    @State private var selectedConversationID: UUID?
    @State private var selectedContact: PhoneContact?
    @State private var selectedCallRecord: CallRecord?

    var body: some View {
        @Bindable var bindableStore = store

        NavigationStack {
            UnifiedSearchContent(
                selectedConversationID: $selectedConversationID,
                selectedContact: $selectedContact,
                selectedCallRecord: $selectedCallRecord,
                onDismissSearch: onCancelSearch
            )
            .navigationTitle("搜索")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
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
        // .searchable 与 .searchFocused 严格限定在聚合搜索 Tab 内部，绝不外泄至其他页面
        .searchable(text: $bindableStore.searchText, prompt: "搜索通话、信息或联系人")
        .searchFocused($isSearchFocused)
        .onAppear {
            Task {
                try? await Task.sleep(for: .milliseconds(80))
                if store.selectedTab == .search {
                    isSearchFocused = true
                }
            }
        }
        .onChange(of: store.selectedTab) { _, newTab in
            if newTab == .search {
                Task {
                    try? await Task.sleep(for: .milliseconds(80))
                    if store.selectedTab == .search {
                        isSearchFocused = true
                    }
                }
            } else {
                isSearchFocused = false
            }
        }
    }
}

private struct UnifiedSearchContent: View {
    @Environment(AppStore.self) private var store
    @Environment(\.isSearching) private var isSearching

    @Binding var selectedConversationID: UUID?
    @Binding var selectedContact: PhoneContact?
    @Binding var selectedCallRecord: CallRecord?
    let onDismissSearch: () -> Void

    @State private var hasActivatedSearch = false
    @State private var flashedRowID: UUID?

    private var query: String {
        store.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var displayedCalls: [CallRecord] {
        if query.isEmpty {
            return Array(store.callRecords.prefix(6))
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
            return Array(store.conversations.prefix(5))
        }
        return store.conversations.filter { conv in
            conv.senderName.localizedCaseInsensitiveContains(query)
                || conv.phoneNumber.localizedCaseInsensitiveContains(query)
                || conv.messages.contains(where: { $0.text.localizedCaseInsensitiveContains(query) })
        }
    }

    private var displayedContacts: [PhoneContact] {
        if query.isEmpty {
            return Array(store.contacts.prefix(5))
        }
        return store.contacts.filter {
            $0.name.localizedCaseInsensitiveContains(query)
                || $0.allPhoneNumbers.contains(where: { $0.number.localizedCaseInsensitiveContains(query) })
                || ($0.company?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    private func flashAndNavigate(_ id: UUID, action: @escaping () -> Void) {
        flashedRowID = id
        Task {
            try? await Task.sleep(for: .milliseconds(90))
            action()
            try? await Task.sleep(for: .milliseconds(160))
            withAnimation(.easeOut(duration: 0.16)) {
                if flashedRowID == id { flashedRowID = nil }
            }
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                if !query.isEmpty && displayedCalls.isEmpty && displayedConversations.isEmpty && displayedContacts.isEmpty {
                    ContentUnavailableView.search(text: query)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 60)
                }

                // 1. 通话聚合结果
                if !displayedCalls.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        sectionHeader(title: "通话") {
                            store.selectedTab = .calls
                        }

                        ForEach(Array(displayedCalls.enumerated()), id: \.element.id) { idx, record in
                            let matchedImage = store.contact(matching: record.phoneNumber)?.avatarImageData
                            HStack(spacing: 0) {
                                Button {
                                    flashAndNavigate(record.id) {
                                        selectedCallRecord = record
                                    }
                                } label: {
                                    HStack(spacing: 12) {
                                        ContactAvatarView(
                                            initials: record.avatarInitials,
                                            symbol: record.avatarSymbol,
                                            imageData: matchedImage,
                                            style: record.avatarHue,
                                            size: 40,
                                            roundedSquare: matchedImage != nil
                                        )
                                        VStack(alignment: .leading, spacing: 3) {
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
                                    .padding(.vertical, 10)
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
                            .background(flashedRowID == record.id ? Color(uiColor: .systemFill) : Color.clear)

                            if idx < displayedCalls.count - 1 {
                                Divider().padding(.leading, 68)
                            }
                        }
                    }
                }

                // 2. 信息聚合结果
                if !displayedConversations.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        sectionHeader(title: "信息") {
                            store.selectedTab = .messages
                        }

                        ForEach(Array(displayedConversations.enumerated()), id: \.element.id) { idx, conv in
                            let matchedImage = store.contact(matching: conv.phoneNumber)?.avatarImageData
                            HStack(spacing: 0) {
                                Button {
                                    flashAndNavigate(conv.id) {
                                        store.markConversationRead(conv.id)
                                        selectedConversationID = conv.id
                                    }
                                } label: {
                                    HStack(spacing: 12) {
                                        ContactAvatarView(
                                            initials: conv.avatarInitials,
                                            symbol: conv.avatarSymbol,
                                            imageData: matchedImage,
                                            style: conv.avatarHue,
                                            size: 40,
                                            roundedSquare: matchedImage != nil
                                        )
                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack {
                                                Text(conv.senderName)
                                                    .font(.body.weight(.semibold))
                                                    .foregroundStyle(.primary)
                                                    .lineLimit(1)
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
                                    .padding(.vertical, 10)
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
                            .background(flashedRowID == conv.id ? Color(uiColor: .systemFill) : Color.clear)

                            if idx < displayedConversations.count - 1 {
                                Divider().padding(.leading, 68)
                            }
                        }
                    }
                }

                // 3. 通讯录聚合结果
                if !displayedContacts.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        sectionHeader(title: "通讯录") {
                            store.selectedTab = .contacts
                        }

                        ForEach(Array(displayedContacts.enumerated()), id: \.element.id) { idx, contact in
                            HStack(spacing: 0) {
                                Button {
                                    flashAndNavigate(contact.id) {
                                        selectedContact = contact
                                    }
                                } label: {
                                    HStack(spacing: 12) {
                                        ContactAvatarView(
                                            initials: contact.avatarInitials,
                                            symbol: contact.avatarSymbol,
                                            imageData: contact.avatarImageData,
                                            style: contact.avatarHue,
                                            size: 38,
                                            roundedSquare: contact.avatarImageData != nil
                                        )
                                        Text(contact.name)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Spacer()
                                    }
                                    .padding(.leading, 16)
                                    .padding(.trailing, 10)
                                    .padding(.vertical, 10)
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
                            .background(flashedRowID == contact.id ? Color(uiColor: .systemFill) : Color.clear)

                            if idx < displayedContacts.count - 1 {
                                Divider().padding(.leading, 66)
                            }
                        }
                    }
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Color(uiColor: .systemBackground))
        .scrollDismissesKeyboard(.immediately)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .onChange(of: isSearching) { wasSearching, nowSearching in
            if nowSearching {
                hasActivatedSearch = true
            } else if wasSearching && hasActivatedSearch && store.selectedTab == .search {
                hasActivatedSearch = false
                onDismissSearch()
            }
        }
    }

    private func sectionHeader(title: String, onSeeAll: @escaping () -> Void) -> some View {
        HStack {
            Text(title)
                .font(.title3.weight(.bold))
                .foregroundStyle(.primary)
            Spacer()
            Button("查看全部", action: onSeeAll)
                .font(.subheadline)
                .foregroundStyle(.blue)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }
}
