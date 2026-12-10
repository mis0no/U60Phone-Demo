import Foundation
import CallKit
import AVFoundation

/// 原生 Apple CallKit + AVAudioSession 桥接：
/// - 拨出与来电均真实上报给 iOS CallKit，通话记录同步留痕至系统自带「电话」App 的最近通话
/// - 严格纯净身份：CXHandle 与 localizedCallerName 仅传联系人姓名或纯号码，绝不拼入归属地/网关信息
/// - 锁屏接听由系统 InCallService 原生渲染锁屏壁纸高斯模糊与液态玻璃界面
@MainActor
final class CallKitManager: NSObject {
    static let shared = CallKitManager()

    private let provider: CXProvider
    private let callController = CXCallController()
    private let audioQueue = DispatchQueue(label: "com.calla.audio.session", qos: .userInitiated)
    private var trackedCallUUIDs: Set<UUID> = []

    var onAnswerFromSystem: ((UUID) -> Void)?
    var onEndFromSystem: ((UUID) -> Void)?
    var onMuteFromSystem: ((UUID, Bool) -> Void)?

    private override init() {
        let config = CXProviderConfiguration()
        config.supportsVideo = false
        config.maximumCallsPerCallGroup = 1
        config.maximumCallGroups = 1
        config.supportedHandleTypes = [.phoneNumber]
        config.includesCallsInRecents = true

        self.provider = CXProvider(configuration: config)
        super.init()
        self.provider.setDelegate(self, queue: .main)
    }

    func reportOutgoingCall(callUUID: UUID, phoneNumber: String, contactName: String?) {
        let handle = CXHandle(type: .phoneNumber, value: phoneNumber)
        let action = CXStartCallAction(call: callUUID, handle: handle)
        action.contactIdentifier = contactName
        let transaction = CXTransaction(action: action)

        trackedCallUUIDs.insert(callUUID)
        callController.request(transaction) { [weak self] error in
            Task { @MainActor in
                guard let self else { return }
                if error == nil {
                    let update = CXCallUpdate()
                    update.remoteHandle = handle
                    update.localizedCallerName = (contactName?.isEmpty == false) ? contactName : phoneNumber
                    update.hasVideo = false
                    self.provider.reportCall(with: callUUID, updated: update)
                    self.provider.reportOutgoingCall(with: callUUID, startedConnectingAt: Date())
                }
            }
        }
    }

    func reportOutgoingConnected(callUUID: UUID, at date: Date) {
        guard trackedCallUUIDs.contains(callUUID) else { return }
        provider.reportOutgoingCall(with: callUUID, connectedAt: date)
    }

    func reportIncomingCall(callUUID: UUID, phoneNumber: String, contactName: String?) {
        let update = CXCallUpdate()
        update.remoteHandle = CXHandle(type: .phoneNumber, value: phoneNumber)
        update.localizedCallerName = (contactName?.isEmpty == false) ? contactName : phoneNumber
        update.hasVideo = false
        update.supportsDTMF = true
        update.supportsHolding = false
        update.supportsGrouping = false
        update.supportsUngrouping = false

        trackedCallUUIDs.insert(callUUID)
        provider.reportNewIncomingCall(with: callUUID, update: update) { _ in }
    }

    func reportMute(callUUID: UUID, isMuted: Bool) {
        guard trackedCallUUIDs.contains(callUUID) else { return }
        let action = CXSetMutedCallAction(call: callUUID, muted: isMuted)
        callController.request(CXTransaction(action: action)) { _ in }
    }

    func reportCallEnded(callUUID: UUID, reason: CXCallEndedReason = .remoteEnded) {
        guard trackedCallUUIDs.remove(callUUID) != nil else { return }
        let endAction = CXEndCallAction(call: callUUID)
        callController.request(CXTransaction(action: endAction)) { _ in }
        provider.reportCall(with: callUUID, endedAt: Date(), reason: reason)
        deactivateAudioSession()
    }

    /// 音频会话配置全部放到后台串行队列执行，彻底杜绝 AVAudioSession IPC 阻塞主线程导致拨号/切页卡顿
    func configureAudioSession(speakerOn: Bool) {
        audioQueue.async {
            let session = AVAudioSession.sharedInstance()
            do {
                try session.setCategory(
                    .playAndRecord,
                    mode: .voiceChat,
                    options: [.allowBluetooth, .duckOthers]
                )
                try session.setActive(true)
                try session.overrideOutputAudioPort(speakerOn ? .speaker : .none)
            } catch {
                // 保持静默容错，不中断 UI 通话状态
            }
        }
    }

    func deactivateAudioSession() {
        audioQueue.async {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}

extension CallKitManager: CXProviderDelegate {
    nonisolated func providerDidReset(_ provider: CXProvider) {
        Task { @MainActor in
            trackedCallUUIDs.removeAll()
            deactivateAudioSession()
        }
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXStartCallAction) {
        Task { @MainActor in
            configureAudioSession(speakerOn: false)
            action.fulfill()
        }
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        Task { @MainActor in
            configureAudioSession(speakerOn: false)
            onAnswerFromSystem?(action.callUUID)
            action.fulfill()
        }
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        Task { @MainActor in
            trackedCallUUIDs.remove(action.callUUID)
            onEndFromSystem?(action.callUUID)
            deactivateAudioSession()
            action.fulfill()
        }
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXSetMutedCallAction) {
        Task { @MainActor in
            onMuteFromSystem?(action.callUUID, action.isMuted)
            action.fulfill()
        }
    }
}
