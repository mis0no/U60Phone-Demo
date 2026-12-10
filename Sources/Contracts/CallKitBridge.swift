import Foundation
import CallKit
import AVFoundation

/// Apple CallKit 与音频会话生命周期桥接（严格遵守 Section 5.5-5.7）：
/// - 系统最近通话身份仅使用联系人名称或号码，绝不拼入归属地、运营商、网关或 SIM 信息
/// - 不篡改系统通话数据库，不伪造归属地副标题
@MainActor
final class CallKitBridge: NSObject {
    static let shared = CallKitBridge()

    private let provider: CXProvider
    private let callController = CXCallController()
    private var activeCallUUIDs: Set<UUID> = []

    var onProviderRequestAnswer: ((UUID) -> Void)?
    var onProviderRequestEnd: ((UUID) -> Void)?
    var onProviderToggleMute: ((UUID, Bool) -> Void)?
    var onProviderSendDTMF: ((UUID, String) -> Void)?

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

    /// 报告呼出电话：CXHandle 与 localizedCallerName 仅包含纯号码或通讯录姓名（零污染）
    func reportOutgoingCallStart(callUUID: UUID, handleNumber: String, contactName: String?) {
        let handle = CXHandle(type: .phoneNumber, value: handleNumber)
        let startAction = CXStartCallAction(call: callUUID, handle: handle)
        startAction.contactIdentifier = contactName
        let transaction = CXTransaction(action: startAction)

        activeCallUUIDs.insert(callUUID)
        callController.request(transaction) { error in
            Task { @MainActor in
                if error != nil {
                    // 无正式 VoIP 签名或模拟器环境下优雅降级，由 App 内通话状态机继续工作
                    DiagnosticLogWhitelist.shared.record(
                        category: "CallKit",
                        action: "startCallTransaction",
                        outcome: "fallback_in_app"
                    )
                } else {
                    self.provider.reportOutgoingCall(with: callUUID, startedConnectingAt: Date())
                    DiagnosticLogWhitelist.shared.record(
                        category: "CallKit",
                        action: "startCallTransaction",
                        outcome: "reported"
                    )
                }
            }
        }
    }

    func reportOutgoingCallConnected(callUUID: UUID, connectedAt: Date) {
        guard activeCallUUIDs.contains(callUUID) else { return }
        provider.reportOutgoingCall(with: callUUID, connectedAt: connectedAt)
    }

    /// 报告来电：严格不把归属地/运营商/网关塞入 localizedCallerName
    func reportIncomingCall(callUUID: UUID, handleNumber: String, contactName: String?) {
        let update = CXCallUpdate()
        update.remoteHandle = CXHandle(type: .phoneNumber, value: handleNumber)
        update.localizedCallerName = (contactName?.isEmpty == false) ? contactName : handleNumber
        update.hasVideo = false
        update.supportsDTMF = true
        update.supportsHolding = false
        update.supportsGrouping = false
        update.supportsUngrouping = false

        activeCallUUIDs.insert(callUUID)
        provider.reportNewIncomingCall(with: callUUID, update: update) { error in
            Task { @MainActor in
                DiagnosticLogWhitelist.shared.record(
                    category: "CallKit",
                    action: "reportIncomingCall",
                    outcome: error == nil ? "reported" : "fallback_in_app"
                )
            }
        }
    }

    func reportCallEnded(callUUID: UUID, reason: CXCallEndedReason = .remoteEnded) {
        guard activeCallUUIDs.remove(callUUID) != nil else { return }
        let endAction = CXEndCallAction(call: callUUID)
        callController.request(CXTransaction(action: endAction)) { _ in }
        provider.reportCall(with: callUUID, endedAt: Date(), reason: reason)
    }

    func configureVoiceAudioSession(speakerOn: Bool) {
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
            DiagnosticLogWhitelist.shared.record(
                category: "AudioSession",
                action: "configureVoice",
                outcome: "error"
            )
        }
    }

    func deactivateVoiceAudioSession() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

extension CallKitBridge: CXProviderDelegate {
    nonisolated func providerDidReset(_ provider: CXProvider) {
        Task { @MainActor in
            activeCallUUIDs.removeAll()
            deactivateVoiceAudioSession()
        }
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        Task { @MainActor in
            configureVoiceAudioSession(speakerOn: false)
            onProviderRequestAnswer?(action.callUUID)
            action.fulfill()
        }
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        Task { @MainActor in
            activeCallUUIDs.remove(action.callUUID)
            onProviderRequestEnd?(action.callUUID)
            deactivateVoiceAudioSession()
            action.fulfill()
        }
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXSetMutedCallAction) {
        Task { @MainActor in
            onProviderToggleMute?(action.callUUID, action.isMuted)
            action.fulfill()
        }
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXPlayDTMFCallAction) {
        Task { @MainActor in
            onProviderSendDTMF?(action.callUUID, action.digits)
            action.fulfill()
        }
    }
}
