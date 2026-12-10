import SwiftUI

enum CallsFilterOption: String, CaseIterable {
    case all = "全部通话"
    case missed = "未接来电"
    case recorded = "有本机录音"
}

struct CallsTabView: View {
    @Environment(VoxoraStore.self) private var store
    @State private var filter: CallsFilterOption = .all
    @State private var isEditing: Bool = false
    @State private var selectedIDs: Set<UUID> = []
    @State private var inspectingRecord: CallRecord?
    @State private var addContactTargetNumber: String?

    private var visibleRecords: [CallRecord] {
        switch filter {
        case .all:
            return store.callRecords
        case .missed:
            return store.callRecords.filter { $0.direction == .missed }
        case .recorded:
            return store.callRecords.filter(\.hasLocalRecording)
        }
    }

    var body: some View {
        NavigationStack {
            List(selection: isEditing ? $selectedIDs : nil) {
                if let banner = store.callsSyncState.statusBannerText {
                    Section {
                        HStack(spacing: 10) {
                            Image(systemName: store.callsSyncState.isWarning ? "wifi.exclamationmark" : "arrow.triangle.2.circlepath")
                                .foregroundStyle(store.callsSyncState.isWarning ? .orange : .secondary)
                            Text(banner)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Spacer()
                            if store.callsSyncState.isWarning {
                                Button("重试") {
                                    store.simulateListSyncState("synced")
                                }
                                .font(.footnote.weight(.semibold))
                            }
                        }
                    }
                }

                if visibleRecords.isEmpty {
                    ContentUnavailableView(
                        filter == .missed ? "没有未接来电" : "暂无通话记录",
                        systemImage: "phone.fill",
                        description: Text("通话记录按原网关与 SIM 线路保存，点击任意记录即可按原线路回拨。")
                    )
                } else {
                    ForEach(visibleRecords) { record in
                        callRow(for: record)
                            .tag(record.id)
                            .swipeActions(edge: .trailing, allowsFullSwipe: !isEditing) {
                                Button(role: .destructive) {
                                    store.deleteCallRecords([record.id])
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                            .contextMenu {
                                Button {
                                    callbackUsingOriginalLine(record)
                                } label: {
                                    Label("按原线路回拨（\(record.simLabel)）", systemImage: "phone")
                                }
                                Button {
                                    store.selectedTab = .messages
                                    _ = store.sendSMS(to: record.phoneNumber, text: "您好，刚看到您的来电。", explicitGatewayID: record.gatewayID, explicitSIMLineID: record.simLineID)
                                } label: {
                                    Label("按原线路回复短信", systemImage: "message")
                                }
                                Button {
                                    addContactTargetNumber = record.phoneNumber
                                } label: {
                                    Label("添加到系统通讯录", systemImage: "person.crop.circle.badge.plus")
                                }
                                Button(role: .destructive) {
                                    store.deleteCallRecords([record.id])
                                } label: {
                                    Label("删除此通话记录", systemImage: "trash")
                                }
                            }
                    }
                }
            }
            .environment(\.editMode, .constant(isEditing ? .active : .inactive))
            .listStyle(.plain)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .navigationTitle("通话")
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
                        .disabled(visibleRecords.isEmpty)
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    if isEditing {
                        Button("删除(\(selectedIDs.count))", role: .destructive) {
                            store.deleteCallRecords(selectedIDs)
                            selectedIDs.removeAll()
                            isEditing = false
                        }
                        .disabled(selectedIDs.isEmpty)
                    } else {
                        Menu {
                            Picker("筛选", selection: $filter) {
                                ForEach(CallsFilterOption.allCases, id: \.self) { opt in
                                    Text(opt.rawValue).tag(opt)
                                }
                            }
                            Divider()
                            Button {
                                store.simulateIncomingCall()
                            } label: {
                                Label("模拟收到网关来电", systemImage: "phone.arrow.down.left")
                            }
                        } label: {
                            Image(systemName: "line.3.horizontal.decrease")
                        }
                    }
                }
            }
            .sheet(item: $inspectingRecord) { record in
                CallRecordDetailSheet(record: record) {
                    inspectingRecord = nil
                    callbackUsingOriginalLine(record)
                }
            }
            .sheet(
                isPresented: Binding(
                    get: { addContactTargetNumber != nil },
                    set: { if !$0 { addContactTargetNumber = nil } }
                )
            ) {
                if let num = addContactTargetNumber {
                    VoxoraSystemNewContactSheet(prefillPhone: num) {
                        addContactTargetNumber = nil
                        Task { await store.refreshContacts() }
                    }
                }
            }
        }
    }

    private func callRow(for record: CallRecord) -> some View {
        HStack(spacing: 12) {
            Button {
                if !isEditing {
                    inspectingRecord = record
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: directionSymbol(for: record.direction))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(record.direction == .missed ? .red : .secondary)
                        .frame(width: 22)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(record.primaryTitle)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(record.direction == .missed ? .red : .primary)
                            .lineLimit(1)

                        HStack(spacing: 6) {
                            Text(record.region)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Text("·")
                                .foregroundStyle(.tertiary)
                            Text(record.simLabel)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color(uiColor: .secondarySystemFill), in: Capsule())

                            if record.hasLocalRecording {
                                Image(systemName: "waveform")
                                    .font(.caption2)
                                    .foregroundStyle(.blue)
                            }
                        }
                    }

                    Spacer(minLength: 8)

                    Text(TimeFormatHelper.shortLabel(for: record.date))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if !isEditing {
                Button {
                    callbackUsingOriginalLine(record)
                } label: {
                    Image(systemName: "phone.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.blue)
                        .frame(width: 34, height: 34)
                        .background(Color(uiColor: .secondarySystemFill), in: Circle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("按原线路回拨")
            }
        }
        .padding(.vertical, 4)
    }

    private func callbackUsingOriginalLine(_ record: CallRecord) {
        // Section 5.9：最近通话回拨严格使用原记录实际线路，不可用时明确提示不静默改默认卡
        store.placeCall(
            to: record.phoneNumber,
            contactName: record.contactName,
            region: record.region,
            explicitGatewayID: record.gatewayID,
            explicitSIMLineID: record.simLineID,
            requireExactOriginalLine: true
        )
    }

    private func directionSymbol(for direction: CallDirection) -> String {
        switch direction {
        case .outgoing: return "phone.arrow.up.right.fill"
        case .incoming, .missed: return "phone.arrow.down.left.fill"
        }
    }
}

private struct CallRecordDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let record: CallRecord
    let onCallback: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(record.primaryTitle)
                            .font(.system(size: 30, weight: .bold))
                        if record.contactName != nil {
                            Text(record.phoneNumber)
                                .font(.title3.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Text(record.region)
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                Section("原通话线路与详情") {
                    LabeledContent("时间", value: TimeFormatHelper.detailLabel(for: record.date))
                    LabeledContent("类型", value: record.direction.rawValue)
                    LabeledContent("时长", value: record.formattedDuration)
                    LabeledContent("网关", value: record.gatewayName)
                    LabeledContent("实际 SIM 线路", value: record.simLabel)
                    LabeledContent("本机通话录音", value: record.hasLocalRecording ? "已保存（可在「我的 → 通话录音」查看）" : "无")
                }

                Section {
                    Button {
                        onCallback()
                    } label: {
                        Label("使用原线路回拨（\(record.simLabel)）", systemImage: "phone.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                } footer: {
                    Text("回拨严格绑定原通话记录对应的网关与 SIM 卡；若原线路离线或已拔出，系统将明确提示而不会静默改用默认卡。")
                }
            }
            .navigationTitle("通话详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
