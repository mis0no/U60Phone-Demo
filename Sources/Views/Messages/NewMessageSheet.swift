import SwiftUI

struct NewMessageSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var recipient: String = ""
    @State private var messageText: String = ""
    let onOpenConversation: (UUID) -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Text("收件人：")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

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
                                    ContactAvatarView(
                                        initials: contact.avatarInitials,
                                        symbol: contact.avatarSymbol,
                                        style: contact.avatarHue,
                                        size: 22
                                    )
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

                // 底部液态玻璃输入栏
                HStack(alignment: .bottom, spacing: 8) {
                    TextField("通过家中联通卡发送短信…", text: $messageText, axis: .vertical)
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
        }
    }
}
