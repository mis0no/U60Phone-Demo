import SwiftUI

struct NewMessageSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var recipient: String
    @State private var messageText: String = ""
    @FocusState private var isMessageFieldFocused: Bool

    let initialRecipientPhone: String
    let initialRecipientName: String?
    let onOpenConversation: (UUID) -> Void

    init(
        initialRecipient: String = "",
        initialRecipientName: String? = nil,
        onOpenConversation: @escaping (UUID) -> Void
    ) {
        _recipient = State(initialValue: initialRecipient)
        self.initialRecipientPhone = initialRecipient
        self.initialRecipientName = initialRecipientName
        self.onOpenConversation = onOpenConversation
    }

    /// 精选最多 12 位快捷推荐联系人（收藏优先，并支持随收件人输入实时过滤），避免系统通讯录几百人一次性渲染液态玻璃卡顿
    private var suggestedContacts: [PhoneContact] {
        let query = recipient.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty && query != initialRecipientPhone {
            let digits = AppStore.normalizeDigits(query)
            return Array(
                store.contacts.filter { c in
                    c.name.localizedCaseInsensitiveContains(query)
                        || (!digits.isEmpty && AppStore.normalizeDigits(c.phoneNumber).contains(digits))
                }
                .prefix(12)
            )
        }
        let favorites = store.contacts.filter(\.isFavorite)
        let others = store.contacts.filter { !$0.isFavorite }
        return Array((favorites + others).prefix(12))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Text("收件人：")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    if let name = initialRecipientName,
                       !name.isEmpty,
                       !initialRecipientPhone.isEmpty,
                       recipient == initialRecipientPhone {
                        Text(name)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.blue)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.blue.opacity(0.14), in: Capsule())
                    }

                    TextField("姓名或中国大陆手机号", text: $recipient)
                        .textContentType(.telephoneNumber)
                        .font(.body)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                Divider()

                // 懒加载快捷联系人推荐（最多 12 枚，0ms 瞬开零卡顿）
                if !suggestedContacts.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        GlassEffectContainer(spacing: 8) {
                            LazyHStack(spacing: 8) {
                                ForEach(suggestedContacts) { contact in
                                    Button {
                                        recipient = contact.phoneNumber
                                        Haptics.light()
                                    } label: {
                                        HStack(spacing: 6) {
                                            ContactAvatarView(contact: contact, size: 22, forceCircle: true)
                                            Text(contact.name)
                                                .font(.caption.weight(.medium))
                                                .lineLimit(1)
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                    }
                                    .buttonStyle(.plain)
                                    .glassEffect(.regular.interactive(), in: .capsule)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                    .frame(height: 56)
                }

                Spacer()

                // 底部液态玻璃输入栏（取消输入框内文字提示）
                HStack(alignment: .bottom, spacing: 8) {
                    TextField("", text: $messageText, axis: .vertical)
                        .focused($isMessageFieldFocused)
                        .lineLimit(1...4)
                        .padding(.leading, 14)
                        .padding(.vertical, 9)

                    let canSend = !recipient.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        && !messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

                    Button {
                        let id = store.startOrOpenConversation(recipient: recipient, initialText: messageText)
                        dismiss()
                        onOpenConversation(id)
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(canSend ? Color.green : Color.gray.opacity(0.35), in: Circle())
                    }
                    .disabled(!canSend)
                    .padding(.trailing, 5)
                    .padding(.bottom, 4)
                }
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
            }
            .navigationTitle("新信息")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("取消") {
                        dismiss()
                    }
                }
            }
            .onAppear {
                if !recipient.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    isMessageFieldFocused = true
                }
            }
        }
    }
}
