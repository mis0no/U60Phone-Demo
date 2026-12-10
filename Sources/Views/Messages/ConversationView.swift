import SwiftUI

struct ConversationView: View {
    @Environment(VoxoraStore.self) private var store
    let conversationID: UUID

    @State private var draftText: String = ""

    private var conversation: SMSConversation? {
        store.conversations.first(where: { $0.id == conversationID })
    }

    private var segInfo: (chars: Int, segments: Int, encoding: String) {
        PhoneNumberHelper.smsSegmentInfo(for: draftText)
    }

    var body: some View {
        Group {
            if let conv = conversation {
                VStack(spacing: 0) {
                    // 实际绑定网关与 SIM 卡条（防止同号码跨卡混淆）
                    HStack(spacing: 6) {
                        Image(systemName: "simcard.fill")
                            .font(.caption)
                            .foregroundStyle(.blue)
                        Text("本会话绑定线路：\(conv.simLabel) · \(conv.gatewayName)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color(uiColor: .secondarySystemBackground))

                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 12) {
                                ForEach(conv.messages) { msg in
                                    messageBubbleRow(msg, conversation: conv)
                                        .id(msg.id)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 14)
                        }
                        .onChange(of: conv.messages.count) { _, _ in
                            if let lastID = conv.messages.last?.id {
                                withAnimation { proxy.scrollTo(lastID, anchor: .bottom) }
                            }
                        }
                    }

                    Divider()

                    // 底部输入框 + 长短信分段提示 + 发送 / 模拟失败重试入口
                    VStack(spacing: 6) {
                        if !draftText.isEmpty {
                            HStack {
                                Text("\(segInfo.encoding) · \(segInfo.chars) 字 · \(segInfo.segments) 段")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                        }

                        HStack(alignment: .bottom, spacing: 10) {
                            TextField("输入短信内容…", text: $draftText, axis: .vertical)
                                .lineLimit(1...5)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                            Button {
                                sendDraft(to: conv, simulateFailure: false)
                            } label: {
                                Image(systemName: "arrow.up.circle.fill")
                                    .font(.system(size: 32))
                            }
                            .disabled(draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .contextMenu {
                                Button("模拟网关发送失败（测试重试）") {
                                    sendDraft(to: conv, simulateFailure: true)
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                    }
                    .padding(.vertical, 8)
                    .background(Color(uiColor: .systemBackground))
                }
                .navigationTitle(conv.displayTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            store.placeCall(
                                to: conv.peerNumber,
                                contactName: conv.peerName,
                                explicitGatewayID: conv.gatewayID,
                                explicitSIMLineID: conv.simLineID,
                                requireExactOriginalLine: true
                            )
                        } label: {
                            Image(systemName: "phone.fill")
                        }
                    }
                }
                .onAppear {
                    store.markConversationRead(conv.id)
                }
            } else {
                ContentUnavailableView(
                    "该会话已删除",
                    systemImage: "trash",
                    description: Text("会话内容已按本机删除水位清理，不会因延迟事件复活。")
                )
            }
        }
    }

    private func sendDraft(to conv: SMSConversation, simulateFailure: Bool) {
        let text = draftText
        draftText = ""
        _ = store.sendSMS(
            to: conv.peerNumber,
            text: text,
            explicitGatewayID: conv.gatewayID,
            explicitSIMLineID: conv.simLineID,
            simulateFailure: simulateFailure
        )
    }

    private func messageBubbleRow(_ msg: SMSMessageItem, conversation: SMSConversation) -> some View {
        VStack(alignment: msg.isFromMe ? .trailing : .leading, spacing: 4) {
            HStack {
                if msg.isFromMe { Spacer(minLength: 48) }

                Text(msg.text)
                    .font(.body)
                    .foregroundStyle(msg.isFromMe ? .white : .primary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        msg.isFromMe ? Color.blue : Color(uiColor: .secondarySystemFill),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                    )

                if !msg.isFromMe { Spacer(minLength: 48) }
            }

            HStack(spacing: 6) {
                Text(TimeFormatHelper.shortLabel(for: msg.date))
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                if msg.segmentCount > 1 {
                    Text("\(msg.segmentCount)段")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                if msg.isFromMe {
                    Text(msg.deliveryState.rawValue)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(msg.deliveryState == .failed ? .red : .secondary)

                    if msg.deliveryState == .failed {
                        Button("重试") {
                            store.retryFailedMessage(conversationID: conversation.id, messageID: msg.id)
                        }
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.red)
                    }
                }
            }
            if let reason = msg.failureReason {
                Text(reason)
                    .font(.caption2)
                    .foregroundStyle(.red)
            }
        }
        .frame(maxWidth: .infinity, alignment: msg.isFromMe ? .trailing : .leading)
    }
}
