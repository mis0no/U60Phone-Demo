import SwiftUI

struct ConversationDetailView: View {
    @Environment(AppStore.self) private var store
    let conversationID: UUID

    @State private var draftText: String = ""
    @FocusState private var isComposerFocused: Bool

    private var conversation: SMSConversation? {
        store.conversations.first(where: { $0.id == conversationID })
    }

    var body: some View {
        Group {
            if let conversation {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            // 顶部短信渠道说明（与 iOS 信息「短信」标识一致）
                            VStack(spacing: 4) {
                                Text("短信 · 中国联通 (U60 Pro)")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                                if let firstDate = conversation.messages.first?.date {
                                    Text(NativeTimeFormatter.detailDateTime(for: firstDate))
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .padding(.top, 12)
                            .padding(.bottom, 10)

                            ForEach(Array(conversation.messages.enumerated()), id: \.element.id) { idx, msg in
                                let isLastInGroup: Bool = {
                                    guard idx + 1 < conversation.messages.count else { return true }
                                    return conversation.messages[idx + 1].isFromMe != msg.isFromMe
                                }()

                                MessageBubbleRow(
                                    message: msg,
                                    showsTail: isLastInGroup,
                                    isLastOverall: idx == conversation.messages.count - 1,
                                    onCopyOTP: { code in
                                        store.copyVerificationCode(code, sender: conversation.senderName)
                                    }
                                )
                                .id(msg.id)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 14)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .safeAreaInset(edge: .bottom) {
                        liquidGlassComposerBar(conversation: conversation)
                    }
                    .onChange(of: conversation.messages.count) { _, _ in
                        if let lastID = conversation.messages.last?.id {
                            withAnimation(.easeOut(duration: 0.25)) {
                                proxy.scrollTo(lastID, anchor: .bottom)
                            }
                        }
                    }
                    .onAppear {
                        store.markConversationRead(conversationID)
                        if let lastID = conversation.messages.last?.id {
                            proxy.scrollTo(lastID, anchor: .bottom)
                        }
                    }
                }
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(.hidden, for: .tabBar)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        Button {
                            store.startOutgoingCall(
                                name: conversation.senderName,
                                number: conversation.phoneNumber
                            )
                        } label: {
                            HStack(spacing: 8) {
                                ContactAvatarView(
                                    initials: conversation.avatarInitials,
                                    symbol: conversation.avatarSymbol,
                                    style: conversation.avatarHue,
                                    size: 28
                                )
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(conversation.senderName)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(conversation.phoneNumber)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                    }

                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            store.startOutgoingCall(
                                name: conversation.senderName,
                                number: conversation.phoneNumber
                            )
                        } label: {
                            Image(systemName: "phone.fill")
                                .foregroundStyle(.green)
                        }
                    }
                }
            } else {
                ContentUnavailableView("对话不存在", systemImage: "message.fill")
            }
        }
    }

    private func liquidGlassComposerBar(conversation: SMSConversation) -> some View {
        GlassEffectContainer(spacing: 10) {
            HStack(alignment: .bottom, spacing: 10) {
                Menu {
                    Button {
                        draftText = "查话费"
                    } label: {
                        Label("快捷填充「查话费」", systemImage: "yensign.circle")
                    }
                    Button {
                        draftText = "我现在在香港，稍后联系您。"
                    } label: {
                        Label("快捷回复「稍后联系」", systemImage: "text.bubble")
                    }
                    Button {
                        store.simulateIncomingOTPSMS()
                    } label: {
                        Label("模拟收到新验证码", systemImage: "key.fill")
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(width: 38, height: 38)
                        .glassEffect(.regular.interactive(), in: .circle)
                }

                HStack(alignment: .bottom, spacing: 8) {
                    TextField("短信 · 中国联通", text: $draftText, axis: .vertical)
                        .lineLimit(1...5)
                        .focused($isComposerFocused)
                        .font(.body)
                        .padding(.leading, 14)
                        .padding(.vertical, 9)

                    let canSend = !draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    Button {
                        let content = draftText
                        draftText = ""
                        store.sendMessage(to: conversation.id, text: content)
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(canSend ? Color.green : Color.gray.opacity(0.35), in: Circle())
                    }
                    .disabled(!canSend)
                    .padding(.trailing, 5)
                    .padding(.bottom, 4)
                }
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 10)
        }
    }
}

private struct MessageBubbleRow: View {
    let message: SMSMessage
    let showsTail: Bool
    let isLastOverall: Bool
    let onCopyOTP: (String) -> Void

    private let iosSMSGreen = Color(red: 0.20, green: 0.78, blue: 0.35)

    var body: some View {
        VStack(alignment: message.isFromMe ? .trailing : .leading, spacing: 5) {
            HStack {
                if message.isFromMe { Spacer(minLength: 56) }

                Text(message.text)
                    .font(.body)
                    .foregroundStyle(message.isFromMe ? .white : .primary)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .padding(message.isFromMe ? .trailing : .leading, showsTail ? 6 : 0)
                    .background(
                        MessageBubbleShape(isFromMe: message.isFromMe, showsTail: showsTail)
                            .fill(message.isFromMe ? iosSMSGreen : Color(uiColor: .secondarySystemFill))
                    )

                if !message.isFromMe { Spacer(minLength: 56) }
            }

            if !message.isFromMe, let code = message.verificationCode {
                Button {
                    onCopyOTP(code)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "key.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.green)
                        Text("复制验证码 \(code)")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.primary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .capsule)
                .padding(.leading, 8)
            }

            if isLastOverall, message.isFromMe, let status = message.deliveryStatus {
                Text(status)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.trailing, 10)
            }
        }
        .padding(.bottom, showsTail ? 4 : 0)
    }
}
