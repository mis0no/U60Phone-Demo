import SwiftUI

struct MessagesTabView: View {
    @Environment(VoxoraStore.self) private var store
    @State private var isEditing: Bool = false
    @State private var selectedIDs: Set<UUID> = []
    @State private var showingNewMessage = false

    var body: some View {
        NavigationStack {
            List(selection: isEditing ? $selectedIDs : nil) {
                if let banner = store.messagesSyncState.statusBannerText {
                    Section {
                        HStack(spacing: 10) {
                            Image(systemName: store.messagesSyncState.isWarning ? "wifi.exclamationmark" : "arrow.triangle.2.circlepath")
                                .foregroundStyle(store.messagesSyncState.isWarning ? .orange : .secondary)
                            Text(banner)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Spacer()
                            if store.messagesSyncState.isWarning {
                                Button("重试") {
                                    store.simulateListSyncState("synced")
                                }
                                .font(.footnote.weight(.semibold))
                            }
                        }
                    }
                }

                if store.conversations.isEmpty {
                    ContentUnavailableView(
                        "暂无短信会话",
                        systemImage: "message.fill",
                        description: Text("来自安卓网关或 Linux 网关的短信事件会按实际 SIM 线路实时同步到这里。")
                    )
                } else {
                    ForEach(store.conversations) { conv in
                        NavigationLink(value: conv.id) {
                            conversationRow(conv)
                        }
                        .tag(conv.id)
                        .swipeActions(edge: .trailing, allowsFullSwipe: !isEditing) {
                            Button(role: .destructive) {
                                store.deleteConversations([conv.id])
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                        .contextMenu {
                            Button {
                                store.markConversationRead(conv.id)
                            } label: {
                                Label("标为已读", systemImage: "checkmark.message")
                            }
                            Button(role: .destructive) {
                                store.deleteConversations([conv.id])
                            } label: {
                                Label("删除此卡会话（不影响其他 SIM）", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .environment(\.editMode, .constant(isEditing ? .active : .inactive))
            .listStyle(.plain)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .navigationTitle("消息")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if isEditing {
                        Button("完成") {
                            isEditing = false
                            selectedIDs.removeAll()
                        }
                    } else {
                        Button("编辑") {
                            isEditing = true
                            selectedIDs.removeAll()
                        }
                        .disabled(store.conversations.isEmpty)
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    if isEditing {
                        Button("删除(\(selectedIDs.count))", role: .destructive) {
                            store.deleteConversations(selectedIDs)
                            selectedIDs.removeAll()
                            isEditing = false
                        }
                        .disabled(selectedIDs.isEmpty)
                    } else {
                        HStack(spacing: 12) {
                            Menu {
                                Button {
                                    // 演示：推送一条时间晚于删除水位的新短信
                                    if let pair = store.resolvedLine(for: store.defaultSMSBinding) ?? store.allAvailableSIMLines.first {
                                        store.ingestIncomingSMSEvent(
                                            peerNumber: "95555",
                                            simLineID: pair.line.id,
                                            gatewayID: pair.gateway.id,
                                            gatewayName: pair.gateway.reportedSystemName,
                                            simLabel: pair.line.shortDisplayLabel,
                                            text: "【招商银行】您的动态验证码为 \(Int.random(in: 100000...999999))，5 分钟内有效。",
                                            eventTimestamp: Date()
                                        )
                                        store.showToast("已通过事件队列收到新短信")
                                    }
                                } label: {
                                    Label("模拟新短信到达", systemImage: "tray.and.arrow.down")
                                }
                                Button {
                                    // 演示：验证早于删除水位的旧事件绝不复活已删会话
                                    if let pair = store.resolvedLine(for: store.defaultSMSBinding) ?? store.allAvailableSIMLines.first {
                                        store.ingestIncomingSMSEvent(
                                            peerNumber: "95555",
                                            simLineID: pair.line.id,
                                            gatewayID: pair.gateway.id,
                                            gatewayName: pair.gateway.reportedSystemName,
                                            simLabel: pair.line.shortDisplayLabel,
                                            text: "【延迟旧事件】这条消息早于删除水位，不应复活。",
                                            eventTimestamp: Date().addingTimeInterval(-3600)
                                        )
                                        store.showToast("已投递延迟旧事件（若已删除 95555 会话则不会复活）")
                                    }
                                } label: {
                                    Label("测试延迟旧事件防复活", systemImage: "clock.arrow.circlepath")
                                }
                            } label: {
                                Image(systemName: "ellipsis.circle")
                            }

                            Button {
                                showingNewMessage = true
                            } label: {
                                Image(systemName: "square.and.pencil")
                            }
                        }
                    }
                }
            }
            .navigationDestination(for: UUID.self) { convID in
                ConversationView(conversationID: convID)
            }
            .sheet(isPresented: $showingNewMessage) {
                NewSMSComposeSheet()
            }
        }
    }

    private func conversationRow(_ conv: SMSConversation) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(conv.unreadCount > 0 ? Color.blue : Color.clear)
                .frame(width: 9, height: 9)
                .padding(.top, 7)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(conv.displayTitle)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)

                    Text(conv.simLabel)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color(uiColor: .secondarySystemFill), in: Capsule())

                    Spacer(minLength: 6)

                    if let date = conv.latestMessage?.date {
                        Text(TimeFormatHelper.shortLabel(for: date))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Text(conv.latestMessage?.text ?? "暂无消息")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2, reservesSpace: true)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct NewSMSComposeSheet: View {
    @Environment(VoxoraStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var recipient: String = ""
    @State private var bodyText: String = ""
    @State private var selectedLineID: String = ""

    private var segInfo: (chars: Int, segments: Int, encoding: String) {
        PhoneNumberHelper.smsSegmentInfo(for: bodyText)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("收件人与发送卡") {
                    TextField("输入手机号码", text: $recipient)
                        .keyboardType(.phonePad)

                    Picker("发送 SIM 线路", selection: $selectedLineID) {
                        ForEach(store.allAvailableSIMLines, id: \.line.id) { pair in
                            Text("\(pair.line.shortDisplayLabel) · \(pair.gateway.reportedSystemName) (\(pair.gateway.status.rawValue))")
                                .tag(pair.line.id)
                        }
                    }
                }

                Section {
                    TextEditor(text: $bodyText)
                        .frame(minHeight: 120)
                } header: {
                    Text("短信正文")
                } footer: {
                    Text("编码 \(segInfo.encoding) · \(segInfo.chars) 字符 · 预计分段 \(segInfo.segments) 条")
                }

                Section {
                    Button {
                        if let pair = store.allAvailableSIMLines.first(where: { $0.line.id == selectedLineID }) {
                            _ = store.sendSMS(
                                to: recipient,
                                text: bodyText,
                                explicitGatewayID: pair.gateway.id,
                                explicitSIMLineID: pair.line.id
                            )
                        } else {
                            _ = store.sendSMS(to: recipient, text: bodyText)
                        }
                        dismiss()
                    } label: {
                        Label("发送短信", systemImage: "paperplane.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(recipient.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .navigationTitle("新建短信")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .onAppear {
                selectedLineID = store.defaultSMSBinding?.simLineID ?? store.allAvailableSIMLines.first?.line.id ?? ""
            }
        }
    }
}
