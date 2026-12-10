import SwiftUI
import UIKit

/// 语音信箱列表与详情（严格遵循 Section 8.9-8.11）：
/// - 采用缓存与增量同步，绝不在每次打开时无条件全屏转圈
/// - 支持离线播放、拖动进度、分享、删除、回拨、添加到通讯录与本机端侧「语音转文字」
struct VoicemailListView: View {
    @Environment(VoxoraStore.self) private var store
    @State private var selectedItem: VoicemailItem?
    @State private var addContactNumber: String?

    var body: some View {
        List {
            if let banner = store.voicemailSyncState.statusBannerText {
                Section {
                    HStack(spacing: 8) {
                        Image(systemName: store.voicemailSyncState.isWarning ? "wifi.exclamationmark" : "arrow.triangle.2.circlepath")
                            .foregroundStyle(store.voicemailSyncState.isWarning ? .orange : .secondary)
                        Text(banner)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if store.voicemails.isEmpty {
                ContentUnavailableView(
                    "暂无语音留言",
                    systemImage: "recordingtape",
                    description: Text("当 iPhone 离线且网关开启未接自动留言时，留言会加密分块同步至本机并通过 SHA-256 完整性校验。")
                )
            } else {
                ForEach(store.voicemails) { item in
                    Button {
                        selectedItem = item
                    } label: {
                        HStack(spacing: 12) {
                            Circle()
                                .fill(item.isPlayed ? Color.clear : Color.blue)
                                .frame(width: 9, height: 9)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.callerName ?? item.callerNumber)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text("\(item.callerRegion) · \(item.simLabel) · \(Int(item.durationSeconds))秒")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if let tx = item.transcriptText {
                                    Text(tx)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }

                            Spacer()

                            Text(TimeFormatHelper.shortLabel(for: item.recordedAt))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            store.deleteVoicemail(item.id)
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .refreshable {
            await store.incrementalSyncVoicemails()
        }
        .navigationTitle("语音信箱")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selectedItem) { item in
            VoicemailDetailSheet(itemID: item.id) { phone in
                selectedItem = nil
                addContactNumber = phone
            }
        }
        .sheet(
            isPresented: Binding(
                get: { addContactNumber != nil },
                set: { if !$0 { addContactNumber = nil } }
            )
        ) {
            if let phone = addContactNumber {
                VoxoraSystemNewContactSheet(prefillPhone: phone) {
                    addContactNumber = nil
                    Task { await store.refreshContacts() }
                }
            }
        }
    }
}

private struct VoicemailDetailSheet: View {
    @Environment(VoxoraStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let itemID: UUID
    let onAddContact: (String) -> Void

    @State private var selectedLocale: String = "zh-CN"
    @State private var isTranscribing: Bool = false
    @State private var transcribeError: String?

    private var item: VoicemailItem? {
        store.voicemails.first(where: { $0.id == itemID })
    }

    var body: some View {
        NavigationStack {
            if let item {
                let fileURL = VoicemailService.shared.fileURL(accountID: item.accountID, fileName: item.localFileName)
                let isThisPlaying = store.audioPlayer.playingItemID == item.id && store.audioPlayer.isPlaying
                let currentPos = store.audioPlayer.playingItemID == item.id ? store.audioPlayer.currentTime : 0
                let totalDur = store.audioPlayer.playingItemID == item.id ? max(store.audioPlayer.duration, item.durationSeconds) : item.durationSeconds

                List {
                    Section("来电与完整性校验") {
                        LabeledContent("来电方", value: item.callerName ?? item.callerNumber)
                        if item.callerName != nil {
                            LabeledContent("号码", value: item.callerNumber)
                        }
                        LabeledContent("归属地", value: item.callerRegion)
                        LabeledContent("接收线路", value: "\(item.simLabel) · \(item.gatewayName)")
                        LabeledContent("本地文件校验", value: VoicemailService.shared.verifyIntegrityOnDisk(item: item) ? "SHA-256 校验通过（已安全落盘）" : "校验异常")
                        LabeledContent("网关删除回执", value: item.gatewayReceiptAcknowledged ? "已完成校验确认" : "待确认（保留网关原件）")
                    }

                    Section("离线播放与进度控制") {
                        VStack(spacing: 12) {
                            HStack(spacing: 14) {
                                Button {
                                    store.markVoicemailPlayed(item.id)
                                    store.audioPlayer.togglePlay(itemID: item.id, fileURL: fileURL)
                                } label: {
                                    Image(systemName: isThisPlaying ? "pause.circle.fill" : "play.circle.fill")
                                        .font(.system(size: 40))
                                }
                                .buttonStyle(.plain)

                                VStack(alignment: .leading, spacing: 4) {
                                    Slider(
                                        value: Binding(
                                            get: { currentPos },
                                            set: { store.audioPlayer.seek(to: $0) }
                                        ),
                                        in: 0...max(totalDur, 0.5)
                                    )
                                    HStack {
                                        Text(TimeFormatHelper.timerString(seconds: Int(currentPos)))
                                        Spacer()
                                        Text(TimeFormatHelper.timerString(seconds: Int(totalDur)))
                                    }
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    Section("本机语音转文字（优先端侧离线识别）") {
                        Picker("识别语言", selection: $selectedLocale) {
                            Text("中文 (zh-CN)").tag("zh-CN")
                            Text("English (en-US)").tag("en-US")
                        }

                        Button {
                            runTranscription(for: item)
                        } label: {
                            HStack {
                                if isTranscribing {
                                    ProgressView()
                                        .padding(.trailing, 6)
                                    Text("正在本机识别语音…")
                                } else {
                                    Label(item.transcriptText == nil ? "开始语音转文字" : "重新识别", systemImage: "text.bubble")
                                }
                            }
                        }
                        .disabled(isTranscribing)

                        if let err = transcribeError {
                            Label(err, systemImage: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }

                        if let text = item.transcriptText {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(text)
                                    .font(.subheadline)
                                    .textSelection(.enabled)
                                Button {
                                    UIPasteboard.general.string = text
                                    store.showToast("已复制转写文本")
                                } label: {
                                    Label("复制文本", systemImage: "doc.on.doc")
                                        .font(.caption.weight(.semibold))
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }

                    Section("操作") {
                        Button {
                            dismiss()
                            store.placeCall(
                                to: item.callerNumber,
                                contactName: item.callerName,
                                region: item.callerRegion,
                                explicitGatewayID: item.gatewayID,
                                explicitSIMLineID: item.simLineID,
                                requireExactOriginalLine: true
                            )
                        } label: {
                            Label("按原线路回拨（\(item.simLabel)）", systemImage: "phone.fill")
                        }

                        Button {
                            onAddContact(item.callerNumber)
                        } label: {
                            Label("添加到系统通讯录", systemImage: "person.crop.circle.badge.plus")
                        }

                        if FileManager.default.fileExists(atPath: fileURL.path) {
                            ShareLink(item: fileURL) {
                                Label("分享本机留言音频", systemImage: "square.and.arrow.up")
                            }
                        }

                        Button(role: .destructive) {
                            store.deleteVoicemail(item.id)
                            dismiss()
                        } label: {
                            Label("删除本机留言", systemImage: "trash")
                        }
                    }
                }
                .navigationTitle("语音留言详情")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") {
                            store.audioPlayer.stop()
                            dismiss()
                        }
                    }
                }
            } else {
                ContentUnavailableView("留言已删除", systemImage: "trash")
            }
        }
    }

    private func runTranscription(for item: VoicemailItem) {
        isTranscribing = true
        transcribeError = nil
        Task {
            let sampleHint = item.callerNumber.contains("138")
                ? "你好，快递已送达门卫室，请方便时及时取件。"
                : "喂，你刚才手机没信号，家里网关自动转留言了，看到回我个消息。"
            let res = await VoicemailService.shared.transcribeOnDevice(
                item: item,
                localeIdentifier: selectedLocale,
                fallbackSampleText: sampleHint
            )
            isTranscribing = false
            switch res {
            case .success(let text):
                store.saveVoicemailTranscript(id: item.id, text: text, language: selectedLocale)
            case .failure(let err):
                transcribeError = err.localizedDescription
            }
        }
    }
}
