import Foundation
import Contacts
import SwiftUI
import Observation
import UIKit

struct ComposeMessageRequest: Identifiable, Equatable {
    let id = UUID()
    let recipientPhone: String
    let recipientName: String?
}

@MainActor
@Observable
final class AppStore {
    var selectedTab: AppTab = .calls
    var searchText: String = ""
    // 跨折叠/展开共享的分栏选中态（TabView 随 horizontalSizeClass 重建时无损保持当前浏览项）
    var selectedCallRecordID: UUID?
    var selectedConversationID: UUID?
    var selectedContactID: UUID?

    var contacts: [PhoneContact] = MockData.contacts()
    var systemContactFilters: [ContactListFilter] = []
    var callRecords: [CallRecord] = MockData.callRecords()
    var conversations: [SMSConversation] = MockData.conversations()
    var gateway: U60GatewayStatus = U60GatewayStatus()

    var activeCall: CallSession?
    var myCardContactID: UUID?
    var showingDeviceSheet: Bool = false
    var hasLoadedSystemContacts: Bool = false
    var contactsRevision: Int = 0
    var pendingConversationIDToOpen: UUID?
    var composeMessageRequest: ComposeMessageRequest?
    var toastMessage: String?
    var toastSymbol: String = "checkmark.circle.fill"

    private var toastTask: Task<Void, Never>?
    private var contactStoreObserver: NSObjectProtocol?
    private static let favoritesStorageKey = "echo.favoriteContactKeys"

    init() {
        bindSystemCallKit()
        observeSystemContactChanges()
        LocalNotificationService.shared.requestAuthorizationIfNeeded()
        Task {
            await syncSystemContacts()
        }
    }

    private func observeSystemContactChanges() {
        contactStoreObserver = NotificationCenter.default.addObserver(
            forName: .CNContactStoreDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.syncSystemContacts()
            }
        }
    }

    private func loadFavoriteKeys() -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: Self.favoritesStorageKey) ?? [])
    }

    private func saveFavoriteKeys(_ keys: Set<String>) {
        UserDefaults.standard.set(Array(keys), forKey: Self.favoritesStorageKey)
    }

    func toggleFavorite(_ contact: PhoneContact) {
        Haptics.light()
        var favKeys = loadFavoriteKeys()
        let key = contact.filterMembershipKey
        let nextFav: Bool
        if let idx = contacts.firstIndex(where: { $0.id == contact.id }) {
            contacts[idx].isFavorite.toggle()
            nextFav = contacts[idx].isFavorite
        } else {
            var added = contact
            added.isFavorite = true
            contacts.append(added)
            nextFav = true
        }
        if nextFav {
            favKeys.insert(key)
        } else {
            favKeys.remove(key)
        }
        saveFavoriteKeys(favKeys)
        showToast(nextFav ? "已添加到个人收藏" : "已从个人收藏移除", symbol: "star.fill")
    }

    private func bindSystemCallKit() {
        CallKitManager.shared.onAnswerFromSystem = { [weak self] uuid in
            guard let self, self.activeCall?.id == uuid else { return }
            self.answerIncomingCall(fromSystemCallKit: true)
        }
        CallKitManager.shared.onEndFromSystem = { [weak self] uuid in
            guard let self, self.activeCall?.id == uuid else { return }
            self.declineOrEndCall(fromSystemCallKit: true)
        }
        CallKitManager.shared.onMuteFromSystem = { [weak self] uuid, isMuted in
            guard let self, self.activeCall?.id == uuid else { return }
            self.activeCall?.isMuted = isMuted
        }
    }

    func syncSystemContacts(showFeedback: Bool = false) async {
        let snapshot = await SystemContactsLoader.shared.requestAndFetchSystemContacts()
        if !snapshot.contacts.isEmpty {
            let favKeys = loadFavoriteKeys()
            var hydrated = snapshot.contacts
            for i in hydrated.indices {
                if favKeys.contains(hydrated[i].filterMembershipKey) {
                    hydrated[i].isFavorite = true
                }
            }
            contacts = hydrated
            systemContactFilters = snapshot.filters
            hasLoadedSystemContacts = true
            contactsRevision += 1
            if showFeedback {
                showToast("已同步 \(snapshot.contacts.count) 位系统通讯录联系人", symbol: "person.crop.circle.badge.checkmark")
            }
        } else if showFeedback {
            showToast("未授权系统通讯录，当前展示本地演示联系人", symbol: "person.crop.circle")
        }
    }

    var totalUnreadMessages: Int {
        conversations.reduce(0) { $0 + $1.unreadCount }
    }

    var totalMissedCalls: Int {
        callRecords.filter { $0.direction == .missed }.count
    }

    var favoriteContacts: [PhoneContact] {
        contacts.filter(\.isFavorite)
    }

    var latestOTPItem: (sender: String, code: String, date: Date, conversationID: UUID)? {
        let candidates: [(String, String, Date, UUID)] = conversations.compactMap { conv in
            guard let msg = conv.messages.last(where: { !$0.isFromMe && $0.verificationCode != nil }),
                  let code = msg.verificationCode else {
                return nil
            }
            return (conv.senderName, code, msg.date, conv.id)
        }
        return candidates.max(by: { $0.2 < $1.2 })
    }

    // MARK: - Lookup

    func contact(matching number: String) -> PhoneContact? {
        let normalized = Self.normalizeDigits(number)
        guard !normalized.isEmpty else { return nil }
        return contacts.first { contact in
            contact.allPhoneNumbers.contains { entry in
                let candidate = Self.normalizeDigits(entry.number)
                return !candidate.isEmpty && (candidate == normalized || candidate.hasSuffix(normalized) || normalized.hasSuffix(candidate))
            }
        }
    }

    func resolveContact(for conversation: SMSConversation) -> PhoneContact {
        if let existing = contact(matching: conversation.phoneNumber) {
            return existing
        }
        return PhoneContact(
            name: conversation.senderName,
            phoneNumber: conversation.phoneNumber,
            region: conversation.isServiceSender ? "官方服务号" : "中国联通短信",
            avatarInitials: conversation.avatarInitials,
            avatarSymbol: conversation.avatarSymbol,
            avatarHue: conversation.avatarHue,
            isFavorite: false,
            notes: "来自家中 U60 Pro 联通卡同步"
        )
    }

    static func normalizeDigits(_ raw: String) -> String {
        raw.filter(\.isNumber)
    }

    // MARK: - Toast Feedback

    func showToast(_ message: String, symbol: String = "checkmark.circle.fill") {
        toastTask?.cancel()
        toastSymbol = symbol
        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
            toastMessage = message
        }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                toastMessage = nil
            }
        }
    }

    func copyVerificationCode(_ code: String, sender: String? = nil) {
        UIPasteboard.general.string = code
        Haptics.success()
        if let sender {
            showToast("已复制「\(sender)」验证码 \(code)", symbol: "doc.on.doc.fill")
        } else {
            showToast("已复制验证码 \(code)", symbol: "doc.on.doc.fill")
        }
    }

    // MARK: - Calling Flow

    func startOutgoingCall(name: String? = nil, number: String, region: String? = nil) {
        let trimmed = number.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        Haptics.medium()

        let matched = contact(matching: trimmed)
        let resolvedName = name ?? matched?.name ?? trimmed
        let resolvedRegion = region ?? (matched?.region.isEmpty == false ? matched?.region : nil) ?? "中国大陆"
        let initials = matched?.avatarInitials ?? String(resolvedName.prefix(1))
        let callID = UUID()

        activeCall = CallSession(
            id: callID,
            displayName: resolvedName,
            phoneNumber: trimmed,
            region: resolvedRegion,
            avatarInitials: initials,
            avatarSymbol: matched?.avatarSymbol,
            avatarHue: matched?.avatarHue ?? .slate,
            isIncoming: false,
            isAnswered: false,
            startedAt: Date(),
            connectedAt: nil,
            isRecording: false
        )

        // 先让通话页全屏淡入过渡零延迟启动（120fps），紧接着在下一轮异步上报 CallKit（音频会话已在后台队列配置，不卡顿主线程）
        let contactName = matched?.name
        Task {
            try? await Task.sleep(for: .milliseconds(50))
            guard activeCall?.id == callID else { return }
            CallKitManager.shared.reportOutgoingCall(
                callUUID: callID,
                phoneNumber: trimmed,
                contactName: contactName
            )
        }

        // 模拟 1.2 秒内经香港阿里云建立 VoLTE 语音通道
        let sessionID = activeCall?.id
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            guard activeCall?.id == sessionID else { return }
            let now = Date()
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                activeCall?.isAnswered = true
                activeCall?.connectedAt = now
            }
            CallKitManager.shared.reportOutgoingConnected(callUUID: callID, at: now)
            Haptics.light()
        }
    }

    func simulateIncomingCall() {
        Haptics.heavy()
        let caller = contacts.first(where: { $0.name == "妈妈" }) ?? contacts.first
        let callID = UUID()
        let displayName = caller?.name ?? "133 1013 9610"
        let phoneNumber = caller?.phoneNumber ?? "133 1013 9610"
        let region = caller?.region.isEmpty == false ? (caller?.region ?? "上海") : "上海"

        activeCall = CallSession(
            id: callID,
            displayName: displayName,
            phoneNumber: phoneNumber,
            region: region,
            avatarInitials: caller?.avatarInitials ?? "",
            avatarSymbol: caller?.avatarSymbol,
            avatarHue: caller?.avatarHue ?? .slate,
            isIncoming: true,
            isAnswered: false,
            startedAt: Date(),
            connectedAt: nil,
            isRecording: false
        )

        // 真实上报 CallKit 来电：锁屏时由系统直接展示原生锁屏壁纸模糊来电界面
        CallKitManager.shared.reportIncomingCall(
            callUUID: callID,
            phoneNumber: phoneNumber,
            contactName: caller?.name
        )
    }

    func scheduleDelayedIncomingCall(seconds: Int = 5) {
        showToast("将在 \(seconds) 秒后触发 CallKit 来电，可现在锁屏体验原生壁纸模糊", symbol: "phone.arrow.down.left")
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            simulateIncomingCall()
        }
    }

    func answerIncomingCall(fromSystemCallKit: Bool = false) {
        guard var session = activeCall else { return }
        if !fromSystemCallKit {
            Haptics.success()
        }
        session.isAnswered = true
        session.connectedAt = Date()
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
            activeCall = session
        }
        CallKitManager.shared.configureAudioSession(speakerOn: session.isSpeakerOn)
    }

    func toggleActiveCallSpeaker() {
        guard activeCall != nil else { return }
        Haptics.light()
        activeCall?.isSpeakerOn.toggle()
        CallKitManager.shared.configureAudioSession(speakerOn: activeCall?.isSpeakerOn ?? false)
    }

    func toggleActiveCallMute() {
        guard let session = activeCall else { return }
        Haptics.light()
        let nextMuted = !session.isMuted
        activeCall?.isMuted = nextMuted
        CallKitManager.shared.reportMute(callUUID: session.id, isMuted: nextMuted)
    }

    /// 真实启动 / 停止 AVAudioRecorder 本地通话录音（.m4a）
    func toggleActiveCallRecording() {
        guard let session = activeCall else { return }
        Haptics.light()
        if session.isRecording {
            if let finished = CallAudioRecorderService.shared.stopRecording() {
                activeCall?.recordingFileName = finished.fileName
            }
            activeCall?.isRecording = false
            activeCall?.recordingStartedAt = nil
        } else {
            let callID = session.id
            Task {
                let ok = await CallAudioRecorderService.shared.startRecording(callID: callID)
                guard activeCall?.id == callID else {
                    if ok { _ = CallAudioRecorderService.shared.stopRecording() }
                    return
                }
                if ok {
                    activeCall?.isRecording = true
                    activeCall?.recordingStartedAt = Date()
                    activeCall?.recordingFileName = "call_\(callID.uuidString).m4a"
                } else {
                    showToast("请在系统设置中允许访问麦克风以开启通话录音", symbol: "mic.slash.fill")
                }
            }
        }
    }

    /// 真实启动 / 停止 SFSpeechRecognizer + AVAudioEngine 端侧实时麦克风转写
    func toggleActiveCallLiveCaptions() {
        guard let session = activeCall else { return }
        Haptics.light()
        let nextShow = !session.showLiveCaptions
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            activeCall?.showLiveCaptions = nextShow
            if nextShow {
                activeCall?.showInCallKeypad = false
                activeCall?.liveCaptionStatusText = "正在启动端侧语音识别…"
            }
        }

        if nextShow {
            let callID = session.id
            Task {
                await LiveSpeechTranscriber.shared.start(
                    onPartialOrFinal: { [weak self] text in
                        guard let self, self.activeCall?.id == callID else { return }
                        self.activeCall?.liveCaptionStatusText = nil
                        let elapsed = max(0, Int(Date().timeIntervalSince(self.activeCall?.connectedAt ?? self.activeCall?.startedAt ?? Date())))
                        let ts = NativeTimeFormatter.timerString(seconds: elapsed)
                        let liveLine = TranscriptLine(speaker: "我（实时识别）", isRemote: false, timestamp: ts, text: text)
                        if self.activeCall?.liveCaptionLines.isEmpty == true {
                            self.activeCall?.liveCaptionLines = [liveLine]
                        } else {
                            self.activeCall?.liveCaptionLines[0] = liveLine
                        }
                    },
                    onError: { [weak self] message in
                        guard let self, self.activeCall?.id == callID else { return }
                        self.activeCall?.liveCaptionStatusText = message
                    }
                )
            }
        } else {
            LiveSpeechTranscriber.shared.stop()
        }
    }

    func declineOrEndCall(fromSystemCallKit: Bool = false) {
        LiveSpeechTranscriber.shared.stop()
        guard let session = activeCall else { return }

        var savedRecordingFileName = session.recordingFileName
        var finishedURL: URL?
        if session.isRecording || CallAudioRecorderService.shared.isRecording {
            if let finished = CallAudioRecorderService.shared.stopRecording() {
                savedRecordingFileName = finished.fileName
                finishedURL = finished.url
            }
        } else if let name = savedRecordingFileName {
            let url = CallAudioRecorderService.fileURL(for: name)
            if FileManager.default.fileExists(atPath: url.path) {
                finishedURL = url
            }
        }

        if !fromSystemCallKit {
            Haptics.medium()
            CallKitManager.shared.reportCallEnded(callUUID: session.id)
        }

        let duration: Int
        if let connectedAt = session.connectedAt {
            duration = max(1, Int(Date().timeIntervalSince(connectedAt)))
        } else {
            duration = 0
        }

        let direction: CallDirection
        if session.isIncoming {
            direction = session.isAnswered ? .incoming : .missed
        } else {
            direction = .outgoing
        }

        let hasRealRecording = (finishedURL != nil)
        let recordID = UUID()
        let record = CallRecord(
            id: recordID,
            displayName: session.displayName,
            phoneNumber: session.phoneNumber,
            region: session.region,
            direction: direction,
            date: Date(),
            durationSeconds: duration,
            hasRecording: hasRealRecording,
            recordingFileName: savedRecordingFileName,
            aiSummary: hasRealRecording ? "已保存本地真实录音（.m4a），端侧 SFSpeechRecognizer 正在转写文稿…" : nil,
            transcript: session.liveCaptionLines,
            avatarInitials: session.avatarInitials,
            avatarSymbol: session.avatarSymbol,
            avatarHue: session.avatarHue
        )

        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            callRecords.insert(record, at: 0)
            activeCall = nil
        }

        // 若存在真实录制的 .m4a 文件，后台调用苹果原生端侧 SFSpeechRecognizer 自动转写文稿
        if let audioURL = finishedURL {
            Task {
                let recognized = await CallAudioRecorderService.shared.transcribeAudioFile(at: audioURL)
                guard let idx = callRecords.firstIndex(where: { $0.id == recordID }) else { return }
                if let recognized, !recognized.isEmpty {
                    callRecords[idx].transcript = [
                        TranscriptLine(speaker: "端侧识别", isRemote: false, timestamp: "00:00", text: recognized)
                    ]
                    callRecords[idx].aiSummary = "已通过苹果端侧语音识别（SFSpeechRecognizer）完成本地录音转文字。"
                } else if callRecords[idx].transcript.isEmpty {
                    callRecords[idx].aiSummary = "已保存本地真实录音（.m4a），可点击播放按钮直接回放。"
                }
            }
        }
    }

    // MARK: - Messaging Flow

    func markConversationRead(_ id: UUID) {
        if let idx = conversations.firstIndex(where: { $0.id == id }) {
            conversations[idx].unreadCount = 0
        }
    }

    func toggleUnreadConversation(_ id: UUID) {
        if let idx = conversations.firstIndex(where: { $0.id == id }) {
            let wasUnread = conversations[idx].unreadCount > 0
            conversations[idx].unreadCount = wasUnread ? 0 : 1
            Haptics.light()
            showToast(wasUnread ? "已标为已读" : "已标为未读", symbol: wasUnread ? "message.fill" : "message.badge.filled.fill")
        }
    }

    func toggleMuteConversation(_ id: UUID) {
        if let idx = conversations.firstIndex(where: { $0.id == id }) {
            conversations[idx].isMuted.toggle()
            Haptics.light()
            showToast(conversations[idx].isMuted ? "已隐藏提醒" : "已恢复提醒", symbol: conversations[idx].isMuted ? "bell.slash.fill" : "bell.fill")
        }
    }

    func togglePinConversation(_ id: UUID) {
        if let idx = conversations.firstIndex(where: { $0.id == id }) {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                conversations[idx].isPinned.toggle()
            }
            Haptics.light()
            showToast(conversations[idx].isPinned ? "已置顶「\(conversations[idx].senderName)」" : "已取消「\(conversations[idx].senderName)」置顶", symbol: conversations[idx].isPinned ? "pin.fill" : "pin.slash")
        }
    }

    func deleteConversation(_ id: UUID) {
        withAnimation {
            conversations.removeAll { $0.id == id }
        }
    }

    func markConversationsRead(_ ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        for idx in conversations.indices where ids.contains(conversations[idx].id) {
            conversations[idx].unreadCount = 0
        }
        Haptics.light()
    }

    func markAllConversationsRead() {
        for idx in conversations.indices {
            conversations[idx].unreadCount = 0
        }
        Haptics.light()
    }

    func markConversationsUnread(_ ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        for idx in conversations.indices where ids.contains(conversations[idx].id) {
            if conversations[idx].unreadCount == 0 {
                conversations[idx].unreadCount = 1
            }
        }
        Haptics.light()
    }

    func deleteConversations(_ ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        withAnimation {
            conversations.removeAll { ids.contains($0.id) }
        }
        Haptics.medium()
    }

    func deleteCallRecord(_ id: UUID) {
        withAnimation {
            callRecords.removeAll { $0.id == id }
        }
    }

    func deleteCallRecords(_ ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        withAnimation {
            callRecords.removeAll { ids.contains($0.id) }
        }
    }

    func addContact(_ contact: PhoneContact) {
        withAnimation {
            contacts.append(contact)
            contactsRevision += 1
        }
        showToast("已将「\(contact.name)」保存到系统通讯录", symbol: "person.crop.circle.badge.checkmark")
    }

    func addPhoneNumber(_ number: String, label: String = "手机", toContactID id: UUID) {
        guard let idx = contacts.firstIndex(where: { $0.id == id }) else { return }
        let normalized = Self.normalizeDigits(number)
        let alreadyExists = contacts[idx].allPhoneNumbers.contains { Self.normalizeDigits($0.number) == normalized }
        let targetName = contacts[idx].name
        let sysID = contacts[idx].systemIdentifier

        if !alreadyExists {
            contacts[idx].phoneNumbers.append(LabeledPhoneNumber(label: label, number: number))
            contactsRevision += 1
        }
        Haptics.success()

        if let sysID, !alreadyExists {
            Task {
                let saved = await SystemContactsLoader.shared.appendPhoneNumber(number, label: label, toSystemIdentifier: sysID)
                if saved {
                    showToast("已将号码真实写入系统联系人「\(targetName)」", symbol: "person.crop.circle.badge.plus")
                    await syncSystemContacts()
                } else {
                    showToast("已添加到「\(targetName)」（系统通讯录写入权限不足）", symbol: "person.crop.circle.badge.plus")
                }
            }
        } else {
            showToast("已将号码添加到「\(targetName)」", symbol: "person.crop.circle.badge.plus")
        }
    }

    func deleteContact(_ id: UUID) {
        guard let target = contacts.first(where: { $0.id == id }) else { return }
        let name = target.name
        let sysID = target.systemIdentifier

        withAnimation {
            contacts.removeAll { $0.id == id }
            contactsRevision += 1
        }
        Haptics.medium()

        if let sysID {
            Task {
                let deleted = await SystemContactsLoader.shared.deleteContact(systemIdentifier: sysID)
                if deleted {
                    showToast("已从系统通讯录删除「\(name)」", symbol: "trash")
                    await syncSystemContacts()
                } else {
                    showToast("删除系统联系人失败，请检查通讯录权限", symbol: "exclamationmark.triangle")
                    await syncSystemContacts()
                }
            }
        } else {
            showToast("已删除联系人「\(name)」", symbol: "trash")
        }
    }

    func setAsMyCard(_ id: UUID) {
        guard let target = contacts.first(where: { $0.id == id }) else { return }
        myCardContactID = id
        Haptics.success()
        showToast("已将「\(target.name)」设为我的名片", symbol: "person.crop.circle")
    }

    func sendMessage(to conversationID: UUID, text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let idx = conversations.firstIndex(where: { $0.id == conversationID }) else { return }

        Haptics.light()
        let outgoing = SMSMessage(
            text: trimmed,
            date: Date(),
            isFromMe: true,
            deliveryStatus: "已通过联通 SMS 发送"
        )
        withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
            conversations[idx].messages.append(outgoing)
        }
        let targetPhone = conversations[idx].phoneNumber

        // 把最新对话置顶到非置顶区首位
        let updated = conversations.remove(at: idx)
        conversations.insert(updated, at: 0)

        // 如果给 10010 或联系人发消息，1.3 秒后给一条真实感模拟回复
        let convID = updated.id
        Task {
            try? await Task.sleep(for: .seconds(1.3))
            guard let currentIdx = conversations.firstIndex(where: { $0.id == convID }) else { return }
            let replyText: String
            if targetPhone == "10010" {
                replyText = "【中国联通】截至当前，您的主卡话费余额 146.80 元，本月已用流量 0.12GB，VoLTE 与短信网关状态正常。"
            } else {
                replyText = "收到！这条短信也是通过家中 U60 Pro 联通卡实时同步过来的。"
            }
            withAnimation(.spring(response: 0.38, dampingFraction: 0.76)) {
                conversations[currentIdx].messages.append(
                    SMSMessage(text: replyText, date: Date(), isFromMe: false)
                )
            }
            Haptics.light()
        }
    }

    /// 查找指定号码是否已有过往短信历史记录（仅匹配真实含消息记录的对话）
    func existingConversationWithHistory(matching phoneNumber: String) -> SMSConversation? {
        let normalized = Self.normalizeDigits(phoneNumber)
        guard !normalized.isEmpty else { return nil }
        return conversations.first { conv in
            guard !conv.messages.isEmpty else { return false }
            let candidate = Self.normalizeDigits(conv.phoneNumber)
            guard !candidate.isEmpty else { return false }
            return candidate == normalized || candidate.hasSuffix(normalized) || normalized.hasSuffix(candidate)
        }
    }

    /// 统一「信息」按钮跳转逻辑：
    /// 1. 短信记录里有过往记录 -> 切至信息页并直接推入该过往对话窗口
    /// 2. 没有过往记录 -> 自下而上弹出非全屏「新信息」Sheet，自动填好收件人
    func openMessageFlow(phoneNumber: String, displayName: String? = nil) {
        let trimmed = phoneNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if let existing = existingConversationWithHistory(matching: trimmed) {
            pendingConversationIDToOpen = existing.id
            selectedTab = .messages
        } else {
            let resolvedName = displayName ?? contact(matching: trimmed)?.name
            composeMessageRequest = ComposeMessageRequest(
                recipientPhone: trimmed,
                recipientName: resolvedName
            )
        }
    }

    /// 支持单人或多人（群发）发送新信息并返回对应会话 ID
    func startOrOpenMultiRecipientConversation(
        recipients: [(name: String, phone: String)],
        initialText: String
    ) -> UUID {
        let cleaned = recipients.filter { !$0.phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if cleaned.count <= 1, let single = cleaned.first {
            return startOrOpenConversation(recipient: single.phone, initialText: initialText)
        }

        let joinedNames = cleaned.map(\.name).joined(separator: "、")
        let joinedPhones = cleaned.map(\.phone).joined(separator: ",")
        let firstInitial = String(cleaned.first?.name.prefix(1) ?? "群")

        let groupConv = SMSConversation(
            senderName: joinedNames,
            phoneNumber: joinedPhones,
            avatarInitials: firstInitial,
            avatarSymbol: "person.2.fill",
            avatarHue: .green,
            messages: []
        )
        conversations.insert(groupConv, at: 0)

        let trimmedText = initialText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedText.isEmpty {
            Haptics.light()
            let outgoing = SMSMessage(
                text: trimmedText,
                date: Date(),
                isFromMe: true,
                deliveryStatus: "已通过联通 SMS 群发给 \(cleaned.count) 位联系人"
            )
            conversations[0].messages.append(outgoing)
        }
        return groupConv.id
    }

    func startOrOpenConversation(recipient: String, initialText: String) -> UUID {
        let trimmedRecipient = recipient.trimmingCharacters(in: .whitespacesAndNewlines)
        let matched = contact(matching: trimmedRecipient)
        let resolvedName = matched?.name ?? trimmedRecipient
        let resolvedPhone = matched?.phoneNumber ?? trimmedRecipient

        if let existing = conversations.first(where: {
            Self.normalizeDigits($0.phoneNumber) == Self.normalizeDigits(resolvedPhone) && !Self.normalizeDigits(resolvedPhone).isEmpty
        }) {
            if !initialText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                sendMessage(to: existing.id, text: initialText)
            }
            return existing.id
        }

        let newConv = SMSConversation(
            senderName: resolvedName,
            phoneNumber: resolvedPhone,
            avatarInitials: matched?.avatarInitials ?? String(resolvedName.prefix(1)),
            avatarSymbol: matched?.avatarSymbol,
            avatarHue: matched?.avatarHue ?? .green,
            messages: []
        )
        conversations.insert(newConv, at: 0)
        if !initialText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            sendMessage(to: newConv.id, text: initialText)
        }
        return newConv.id
    }

    func simulateIncomingOTPSMS() {
        let code = String(Int.random(in: 100000...999999))
        let text = "【中国银行】您正在登录手机银行，短信验证码 \(code)，5 分钟内有效，请勿向他人泄露。"
        let msg = SMSMessage(text: text, date: Date(), isFromMe: false, verificationCode: code)

        if let idx = conversations.firstIndex(where: { $0.phoneNumber == "95566" }) {
            conversations[idx].messages.append(msg)
            conversations[idx].unreadCount += 1
            let item = conversations.remove(at: idx)
            conversations.insert(item, at: 0)
        } else {
            let conv = SMSConversation(
                senderName: "中国银行",
                phoneNumber: "95566",
                avatarInitials: "中",
                avatarSymbol: "building.columns.fill",
                avatarHue: .red,
                unreadCount: 1,
                isServiceSender: true,
                messages: [msg]
            )
            conversations.insert(conv, at: 0)
        }
        Haptics.success()
        LocalNotificationService.shared.postSMSBanner(sender: "中国银行", body: text)
        showToast("收到中国银行验证码 \(code) · 已自动识别", symbol: "message.badge.filled.fill")
    }
}
