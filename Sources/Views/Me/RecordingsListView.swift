import SwiftUI

/// 本机双声道通话录音列表（严格按 Section 7：仅存本机不上传云端，支持回放、进度条、分享、删除）
struct RecordingsListView: View {
    @Environment(VoxoraStore.self) private var store

    var body: some View {
        List {
            if store.recordings.isEmpty {
                ContentUnavailableView(
                    "暂无本机通话录音",
                    systemImage: "waveform.circle",
                    description: Text("通话接通后可手动开启双声道录音。录音仅保存在 iPhone 本机应用沙盒，不会上传至云端。")
                )
            } else {
                ForEach(store.recordings) { rec in
                    let url = AudioRecordingService.shared.fileURL(accountID: rec.accountID, fileName: rec.fileName)
                    let isPlayingThis = store.audioPlayer.playingItemID == rec.id && store.audioPlayer.isPlaying
                    let pos = store.audioPlayer.playingItemID == rec.id ? store.audioPlayer.currentTime : 0
                    let dur = store.audioPlayer.playingItemID == rec.id ? max(store.audioPlayer.duration, rec.durationSeconds) : rec.durationSeconds

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(rec.peerDisplayName)
                                    .font(.headline)
                                Text("\(rec.simLabel) · \(TimeFormatHelper.detailLabel(for: rec.createdAt))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text("\(rec.channelLayout) · \(ByteCountFormatter.string(fromByteCount: rec.fileSizeBytes, countStyle: .file))")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                store.audioPlayer.togglePlay(itemID: rec.id, fileURL: url)
                            } label: {
                                Image(systemName: isPlayingThis ? "pause.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 32))
                                    .foregroundStyle(.blue)
                            }
                            .buttonStyle(.plain)
                        }

                        if store.audioPlayer.playingItemID == rec.id {
                            VStack(spacing: 4) {
                                Slider(
                                    value: Binding(
                                        get: { pos },
                                        set: { store.audioPlayer.seek(to: $0) }
                                    ),
                                    in: 0...max(dur, 0.5)
                                )
                                HStack {
                                    Text(TimeFormatHelper.timerString(seconds: Int(pos)))
                                    Spacer()
                                    Text(TimeFormatHelper.timerString(seconds: Int(dur)))
                                }
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                            }
                        }

                        if rec.isPartialDueToInterruption, let note = rec.note {
                            Label(note, systemImage: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                        }

                        HStack(spacing: 16) {
                            if FileManager.default.fileExists(atPath: url.path) {
                                ShareLink(item: url) {
                                    Label("分享 WAV", systemImage: "square.and.arrow.up")
                                        .font(.caption.weight(.medium))
                                }
                            }
                            Spacer()
                            Button(role: .destructive) {
                                store.deleteLocalRecording(rec.id)
                            } label: {
                                Label("删除", systemImage: "trash")
                                    .font(.caption.weight(.medium))
                            }
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
        .navigationTitle("通话录音（本机）")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            store.audioPlayer.stop()
        }
    }
}
