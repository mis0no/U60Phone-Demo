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

                // 快捷联系人推荐
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.contacts) { contact in
                            Button {
                                recipient = contact.phoneNumber
                                Haptics.light()
                            } label: {
                                HStack(spacing: 6) {
                                    ContactAvatarView(contact: contact, size: 22, forceCircle: true)
                                    Text(contact.name)
                                        .font(.caption.weight(.medium))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                            }
                            .buttonStyle(.plain)
                            .glassEffect(.regular.interactive(), in: .capsule)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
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
