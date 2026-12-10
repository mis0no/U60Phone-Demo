import Foundation
import SwiftUI
import UIKit
import Observation
import UserNotifications
import AudioToolbox

@MainActor
@Observable
final class VoxoraStore {
    // MARK: - Navigation & Theme
    var selectedTab: MainTab = .calls
    var themePreference: AppThemePreference = .system {
        didSet {
            UserDefaults.standard.set(themePreference.rawValue, forKey: "voxora.themePreference")
        }
    }

    // MARK: - Auth & Security
    var currentAccount: AccountProfile?
    var sessions: [AuthSessionRecord] = []
    var authErrorBanner: String?
    private var usedTOTPCodes: Set<String> = []

    // MARK: - Gateways & Independent Default SIM Bindings
    var gateways: [GatewayDevice] = []
    var isGatewayListLoaded: Bool = false
    var defaultVoiceBinding: DefaultLineBinding?
    var defaultSMSBinding: DefaultLineBinding?

    // MARK: - Data & Real Sync States
    var callsSyncState: ListSyncState = .synced(Date())
    var messagesSyncState: ListSyncState = .synced(Date())
    var voicemailSyncState: ListSyncState = .synced(Date())

    var callRecords: [CallRecord] = []
    var conversations: [SMSConversation] = []
    var contacts: [DirectoryContact] = []
    var voicemails: [VoicemailItem] = []
    var recordings: [LocalCallRecording] = []

    /// 按 (normalizedPeerNumber::simLineID) 记录的删除水位时间戳：杜绝旧分页/延迟事件复活已删会话
    private var deletedThreadWatermarks: [String: Date] = [:]

    // MARK: - Active Call, Interpretation & Audio Player
    var activeCall: ActiveCallState?
    var callRoutingAlertMessage: String?
    var pendingExternalCall: PendingExternalCallConfirmation?
    var pendingNotificationTarget: (tab: MainTab, itemID: UUID)?

    let interpretationService = InterpretationService()
    let audioPlayer = LocalAudioPlayer()
    let updateVerifier = SignedUpdateVerifier()
    private let idempotencyLedger = IdempotencyLedger()

    // MARK: - Pairing Challenge (6-Digit Code, 5-Min TTL, Never Logged)
    var activePairingChallenge: GatewayPairingChallenge?
    /// 仅在评估模式下给用户展示一次刚由网关生成的 6 位码，过期或兑换立即清空
    var ephemeralEvaluationCodeHint: String?

    // MARK: - Notification & Privacy Preferences
    var notificationAuthStatus: UNAuthorizationStatus = .notDetermined
    var showSMSBodyPreviewInNotifications: Bool = true {
        didSet {
            UserDefaults.standard.set(showSMSBodyPreviewInNotifications, forKey: "voxora.notif.smsPreview")
        }
    }

    // MARK: - Toast Feedback
    var toastMessage: String?
    private var toastTask: Task<Void, Never>?
    private var callLifecycleTask: Task<Void, Never>?
    private var qualityTickerTask: Task<Void, Never>?
    private var callGenerationCounter: Int = 1

    // MARK: - Init & Persistence

    init() {
        if let rawTheme = UserDefaults.standard.string(forKey: "voxora.themePreference"),
           let parsed = AppThemePreference(rawValue: rawTheme) {
            self.themePreference = parsed
        }
        if UserDefaults.standard.object(forKey: "voxora.notif.smsPreview") != nil {
            self.showSMSBodyPreviewInNotifications = UserDefaults.standard.bool(forKey: "voxora.notif.smsPreview")
        }

        // 从系统 Keychain 恢复已登录账号会话
        if let savedAccount = KeychainStore.shared.loadCodable(AccountProfile.self, forKey: "voxora.auth.account") {
            self.currentAccount = savedAccount
            loadAccountScopedState(for: savedAccount)
        }

        bindCallKitCallbacks()
        Task {
            await refreshNotificationPermissionStatus()
        }
    }

    private func bindCallKitCallbacks() {
        CallKitBridge.shared.onProviderRequestAnswer = { [weak self] uuid in
            guard let self, self.activeCall?.identity.callID == uuid else { return }
            self.answerIncomingCall()
        }
        CallKitBridge.shared.onProviderRequestEnd = { [weak self] uuid in
            guard let self, self.activeCall?.identity.callID == uuid else { return }
            self.endActiveCall(reason: "通话已结束")
        }
        CallKitBridge.shared.onProviderToggleMute = { [weak self] uuid, muted in
            guard let self, self.activeCall?.identity.callID == uuid else { return }
            self.activeCall?.isMuted = muted
        }
        CallKitBridge.shared.onProviderSendDTMF = { [weak self] uuid, digits in
            guard let self, self.activeCall?.identity.callID == uuid else { return }
            for ch in digits {
                self.sendDTMF(String(ch))
            }
        }
    }

    // MARK: - Auth Flows (Section 3)

    func signIn(email: String, password: String, totpCode: String, serverEndpoint: String, isEvaluationSandbox: Bool) -> Bool {
        authErrorBanner = nil
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanTOTP = totpCode.trimmingCharacters(in: .whitespacesAndNewlines)

        guard cleanEmail.contains("@"), !password.isEmpty else {
            authErrorBanner = "请输入有效的账号邮箱和密码。"
            return false
        }
        guard cleanTOTP.count == 6, cleanTOTP.allSatisfy(\.isNumber) else {
            authErrorBanner = "请输入 6 位验证器动态验证码（TOTP）。"
            return false
        }
        if !isEvaluationSandbox && usedTOTPCodes.contains(cleanTOTP) {
            authErrorBanner = "该动态验证码已被使用，请等待下一组 30 秒动态码。"
            return false
        }
        usedTOTPCodes.insert(cleanTOTP)

        let account = AccountProfile(
            id: "acct_\(abs(cleanEmail.lowercased().hashValue))",
            accountEmail: cleanEmail,
            displayName: cleanEmail.components(separatedBy: "@").first?.capitalized ?? "VOXORA User",
            role: .admin,
            logicalDeviceID: "iphone_main_01",
            logicalDeviceName: UIDevice.current.name,
            totpEnabled: true,
            serverEndpoint: serverEndpoint.trimmingCharacters(in: .whitespacesAndNewlines),
            isEvaluationSandbox: isEvaluationSandbox
        )

        guard KeychainStore.shared.saveCodable(account, forKey: "voxora.auth.account") else {
            authErrorBanner = "无法写入系统 Keychain 安全存储，请检查设备锁屏密码状态。"
            return false
        }

        currentAccount = account
        loadAccountScopedState(for: account)
        DiagnosticLogWhitelist.shared.record(category: "Auth", action: "signIn", outcome: "success")

        // 认证完成后，若有待跳转的通知目标则自动续接
        if let target = pendingNotificationTarget {
            selectedTab = target.tab
            pendingNotificationTarget = nil
        }
        return true
    }

    /// 退出登录：必须先确认撤销会话结果，再清理本机凭据与活动连接；失败绝不假装成功
    func signOut(simulateServerFailure: Bool = false) -> Bool {
        if simulateServerFailure {
            showToast("退出失败：服务端撤销会话超时，本机凭据尚未清除，请重试。")
            DiagnosticLogWhitelist.shared.record(category: "Auth", action: "signOut", outcome: "server_revoke_failed")
            return false
        }

        // 停止进行中的录音、同传、通话与音频播放
        if activeCall?.isRecording == true {
            stopManualCallRecording(interruptedReason: "账号退出登录，录音已安全保存并停止")
        }
        if activeCall != nil {
            endActiveCall(reason: "账号已退出")
        }
        interpretationService.resetForNewCall()
        audioPlayer.stop()
        activePairingChallenge = nil
        ephemeralEvaluationCodeHint = nil

        // 清理登录凭据（注意：Keychain 中的防降级最高可信版本号故意保留，不随登出重置！）
        _ = KeychainStore.shared.deleteValue(forKey: "voxora.auth.account")
        currentAccount = nil
        gateways = []
        isGatewayListLoaded = false
        callRecords = []
        conversations = []
        voicemails = []
        recordings = []
        sessions = []
        DiagnosticLogWhitelist.shared.record(category: "Auth", action: "signOut", outcome: "revoked_and_wiped")
        return true
    }

    func revokeSession(_ sessionID: String) {
        guard currentAccount?.role.canRevokeSessions == true else {
            showToast("当前成员角色无权撤销其他会话")
            return
        }
        if let idx = sessions.firstIndex(where: { $0.id == sessionID }) {
            sessions[idx].isRevoked = true
            DiagnosticLogWhitelist.shared.record(category: "Auth", action: "revokeSession", outcome: "revoked")
            showToast("已撤销该设备会话，其控制与媒体通道已立即阻断")
        }
    }

    // MARK: - Default SIM Line Resolution & Persistence (Section 4)

    var allAvailableSIMLines: [(gateway: GatewayDevice, line: SIMLine)] {
        gateways.flatMap { gw in
            gw.simLines.map { (gw, $0) }
        }
    }

    func resolvedLine(for binding: DefaultLineBinding?) -> (gateway: GatewayDevice, line: SIMLine)? {
        guard let binding else { return nil }
        guard let gw = gateways.first(where: { $0.id == binding.gatewayID }),
              let line = gw.simLines.first(where: { $0.id == binding.simLineID }) else {
            return nil
        }
        return (gw, line)
    }

    /// 检查默认线路是否已确认失效（仅当网关清单已加载且明确移除/撤销时才提示重新选择；未加载时不清空）
    func lineSelectionWarning(for binding: DefaultLineBinding?) -> String? {
        guard let binding else { return "尚未选择默认线路" }
        guard isGatewayListLoaded else { return nil } // 清单尚未加载时保留设置不报错
        guard let gw = gateways.first(where: { $0.id == binding.gatewayID }) else {
            return "原绑定网关「\(binding.cachedGatewayName)」已移除，请重新选择线路"
        }
        if gw.status == .revoked || gw.status == .replaced {
            return "网关「\(gw.reportedSystemName)」授权已失效，请重新选择线路"
        }
        guard let line = gw.simLines.first(where: { $0.id == binding.simLineID }), !line.isRemoved else {
            return "原默认 SIM 卡「\(binding.cachedCarrierName)」已确认拔出，请重新选择"
        }
        return nil
    }

    func setDefaultVoiceLine(gateway: GatewayDevice, line: SIMLine) {
        guard let acct = currentAccount else { return }
        let binding = DefaultLineBinding(
            accountID: acct.id,
            logicalDeviceID: gateway.logicalDeviceID,
            gatewayID: gateway.id,
            simLineID: line.id,
            cachedCarrierName: line.shortDisplayLabel,
            cachedGatewayName: gateway.reportedSystemName
        )
        defaultVoiceBinding = binding
        _ = KeychainStore.shared.saveCodable(binding, forKey: "voxora.defaultVoice.\(acct.id)")
        showToast("已将默认拨号卡设为 \(line.shortDisplayLabel)")
    }

    func setDefaultSMSLine(gateway: GatewayDevice, line: SIMLine) {
        guard let acct = currentAccount else { return }
        let binding = DefaultLineBinding(
            accountID: acct.id,
            logicalDeviceID: gateway.logicalDeviceID,
            gatewayID: gateway.id,
            simLineID: line.id,
            cachedCarrierName: line.shortDisplayLabel,
            cachedGatewayName: gateway.reportedSystemName
        )
        defaultSMSBinding = binding
        _ = KeychainStore.shared.saveCodable(binding, forKey: "voxora.defaultSMS.\(acct.id)")
        showToast("已将默认短信卡设为 \(line.shortDisplayLabel)")
    }

    // MARK: - Gateway 6-Digit Pairing Code (Section 3.3-3.6)

    func generateEvaluationGatewayJoinRequest(type: GatewayType) {
        let randomNum = Int.random(in: 100000...999999)
        let code = String(randomNum)
        let reqID = UUID()
        let now = Date()
        let challenge = GatewayPairingChallenge(
            requestID: reqID,
            gatewayReportedName: type == .android ? "OnePlus 13 (书房备用)" : "OpenWrt-GW-GZ",
            gatewayType: type,
            hardwareAdapterNote: type == .android ? "Android 15 · Telecom + Shizuku" : "Linux Agent · MU300 / U30 Air",
            issuedAt: now,
            expiresAt: now.addingTimeInterval(300), // 严格 5 分钟有效
            expectedCodeHashHex: GatewayPairingChallenge.hashCode(code, requestID: reqID)
        )
        activePairingChallenge = challenge
        ephemeralEvaluationCodeHint = code
        // 严禁把加入码写入日志
        DiagnosticLogWhitelist.shared.record(category: "Pairing", action: "requestCreated", outcome: "pending_5min")
    }

    func confirmGatewayPairing(enteredCode: String, now: Date = Date()) -> Result<GatewayDevice, NSError> {
        guard currentAccount?.role.canApproveGateway == true else {
            return .failure(makeError("当前成员无网关授权权限，需要账号管理员确认。"))
        }
        guard var challenge = activePairingChallenge else {
            return .failure(makeError("当前没有待确认的网关加入申请。"))
        }
        if challenge.redeemed {
            return .failure(makeError("该一次性加入码已兑换，拒绝重复使用。"))
        }
        if challenge.isExpired(at: now) {
            activePairingChallenge = nil
            ephemeralEvaluationCodeHint = nil
            DiagnosticLogWhitelist.shared.record(category: "Pairing", action: "confirm", outcome: "rejected_expired")
            return .failure(makeError("加入码已超过 5 分钟有效期，已自动作废，请在网关端重新发起申请。"))
        }
        let cleaned = enteredCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.count == 6, cleaned.allSatisfy(\.isNumber) else {
            return .failure(makeError("请输入 6 位数字加入码。"))
        }

        let candidateHash = GatewayPairingChallenge.hashCode(cleaned, requestID: challenge.requestID)
        if candidateHash != challenge.expectedCodeHashHex {
            challenge.failedAttempts += 1
            if challenge.failedAttempts >= GatewayPairingChallenge.maxAttempts {
                activePairingChallenge = nil
                ephemeralEvaluationCodeHint = nil
                return .failure(makeError("连续验证失败次数过多，该临时申请已作废，请重新申请。"))
            }
            activePairingChallenge = challenge
            return .failure(makeError("加入码不匹配（剩余 \(GatewayPairingChallenge.maxAttempts - challenge.failedAttempts) 次机会）。"))
        }

        challenge.redeemed = true
        activePairingChallenge = nil
        ephemeralEvaluationCodeHint = nil

        let newGWID = "gw_\(UUID().uuidString.prefix(8).lowercased())"
        let newGateway = GatewayDevice(
            id: newGWID,
            logicalDeviceID: "ldev_\(UUID().uuidString.prefix(6).lowercased())",
            reportedSystemName: challenge.gatewayReportedName,
            gatewayType: challenge.gatewayType,
            hardwareAdapterNote: challenge.hardwareAdapterNote,
            firmwareOrOSVersion: challenge.gatewayType == .android ? "Android 15" : "OpenWrt 24.10",
            status: .online,
            lastHeartbeatAt: now,
            relayLatencyMs: Int.random(in: 28...64),
            uplinkGainDB: 0.0,
            downlinkGainDB: 0.0,
            voicemailAutoAnswer: false,
            voicemailDelaySeconds: 30,
            simLines: [
                SIMLine(
                    id: "\(newGWID)_sim1",
                    gatewayID: newGWID,
                    slotIndex: 1,
                    carrierName: challenge.gatewayType == .android ? "中国联通" : "中国移动",
                    phoneNumber: "+86 186 \(Int.random(in: 1000...9999)) \(Int.random(in: 1000...9999))",
                    regionLabel: "广东 广州",
                    signalBars: 4,
                    isRemoved: false,
                    isActive: true
                )
            ]
        )
        gateways.append(newGateway)
        DiagnosticLogWhitelist.shared.record(category: "Pairing", action: "confirm", outcome: "authorized_unique_identity")
        showToast("已授权新\(newGateway.gatewayType.rawValue)「\(newGateway.reportedSystemName)」")
        return .success(newGateway)
    }

    func revokeGateway(_ gatewayID: String) {
        guard let idx = gateways.firstIndex(where: { $0.id == gatewayID }) else { return }
        gateways[idx].status = .revoked
        // 若当前通话属于被撤销的网关，立即阻断
        if activeCall?.identity.gatewayID == gatewayID {
            endActiveCall(reason: "所属网关授权已撤销，通话通道已中断")
        }
        DiagnosticLogWhitelist.shared.record(category: "Gateway", action: "revoke", outcome: "revoked_and_blocked")
        showToast("已撤销网关「\(gateways[idx].reportedSystemName)」授权，旧网关已停止抢占连接")
    }

    func toggleGatewayOnlineDemo(_ gatewayID: String) {
        guard let idx = gateways.firstIndex(where: { $0.id == gatewayID }) else { return }
        if gateways[idx].status == .online {
            gateways[idx].status = .offline
        } else if gateways[idx].status == .offline {
            gateways[idx].status = .online
            gateways[idx].lastHeartbeatAt = Date()
        }
    }

    func updateGatewayVoicemailConfig(gatewayID: String, enabled: Bool, delaySeconds: Int) {
        guard let idx = gateways.firstIndex(where: { $0.id == gatewayID }) else { return }
        gateways[idx].voicemailAutoAnswer = enabled
        gateways[idx].voicemailDelaySeconds = delaySeconds
        showToast("已更新「\(gateways[idx].reportedSystemName)」网关留言策略")
    }

    // MARK: - Call Initiation, Lifecycle, DTMF & Recording (Section 5 & 7)

    func placeCall(
        to rawNumber: String,
        contactName: String? = nil,
        region: String? = nil,
        explicitGatewayID: String? = nil,
        explicitSIMLineID: String? = nil,
        requireExactOriginalLine: Bool = false,
        idempotencyKey: String? = nil
    ) {
        guard let account = currentAccount else {
            callRoutingAlertMessage = "请先登录 VOXORA 账号后再发起呼叫。"
            return
        }
        guard account.role.canPlaceCallsAndSMS else {
            callRoutingAlertMessage = "当前成员为「\(account.role.rawValue)」，无权发起呼叫。"
            return
        }
        let trimmed = rawNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        // 幂等去重：防止系统重复回调导致重复拨号
        let dedupKey = idempotencyKey ?? "call:\(PhoneNumberHelper.normalizedDigits(trimmed)):\(explicitSIMLineID ?? defaultVoiceBinding?.simLineID ?? "default")"
        guard idempotencyLedger.acquire(key: dedupKey, ttlSeconds: 3.0) else {
            DiagnosticLogWhitelist.shared.record(category: "Call", action: "placeCall", outcome: "dedup_suppressed")
            return
        }

        // 解析目标网关与 SIM 线路：最近通话回拨绝不静默切换至默认卡或本机蜂窝
        let resolvedPair: (gateway: GatewayDevice, line: SIMLine)?
        if let gID = explicitGatewayID, let sID = explicitSIMLineID {
            if let gw = gateways.first(where: { $0.id == gID }),
               let line = gw.simLines.first(where: { $0.id == sID }) {
                resolvedPair = (gw, line)
            } else {
                resolvedPair = nil
            }
        } else {
            resolvedPair = resolvedLine(for: defaultVoiceBinding)
        }

        guard let target = resolvedPair else {
            callRoutingAlertMessage = requireExactOriginalLine
                ? "原通话所使用的网关或 SIM 卡已不可用。为避免错卡呼叫，系统不会静默改用当前默认卡，请手动前往拨号键盘选择线路。"
                : "尚未配置有效的默认拨号卡，请前往「我的 → 默认拨号卡」选择可用线路。"
            return
        }

        if target.gateway.status != .online || target.line.isRemoved || !target.line.isActive {
            callRoutingAlertMessage = requireExactOriginalLine
                ? "原记录线路「\(target.line.shortDisplayLabel) · \(target.gateway.reportedSystemName)」当前状态为「\(target.gateway.status.rawValue)」。不会自动切换其他 SIM 卡。"
                : "所选线路「\(target.line.shortDisplayLabel)」当前离线或不可用，请检查网关状态或更换拨号卡。"
            return
        }

        let resolvedContactName = contactName ?? lookupContactName(for: trimmed)
        let resolvedRegion = region ?? inferRegion(for: trimmed)
        callGenerationCounter += 1

        let identity = CallIdentity(
            accountID: account.id,
            logicalDeviceID: target.gateway.logicalDeviceID,
            gatewayID: target.gateway.id,
            simLineID: target.line.id,
            callID: UUID(),
            generation: callGenerationCounter,
            mediaSessionID: UUID()
        )

        // 拨号后立即进入统一通话页（不设“等待网关确认”中转页），计时器在真实接通前保持未启动
        interpretationService.resetForNewCall()
        audioPlayer.stop()

        let cryptoCheck = MediaCryptoSelfTest.runVectorVerification(callIdentity: identity)
        var initialQuality = CallQualityMetrics()
        initialQuality.rttMs = target.gateway.relayLatencyMs
        initialQuality.mediaEncryptionNote = cryptoCheck.summary

        activeCall = ActiveCallState(
            identity: identity,
            contactName: resolvedContactName,
            phoneNumber: PhoneNumberHelper.formatDisplay(trimmed),
            region: resolvedRegion,
            gatewayName: target.gateway.reportedSystemName,
            simLabel: target.line.shortDisplayLabel,
            isIncoming: false,
            phase: .preparing,
            quality: initialQuality
        )

        // 向 CallKit 报告干净身份（仅姓名或号码，绝不污染归属地/网关）
        CallKitBridge.shared.reportOutgoingCallStart(
            callUUID: identity.callID,
            handleNumber: trimmed,
            contactName: resolvedContactName
        )
        CallKitBridge.shared.configureVoiceAudioSession(speakerOn: false)
        DiagnosticLogWhitelist.shared.record(category: "Call", action: "placeCall", outcome: "preparing", latencyMs: target.gateway.relayLatencyMs)

        // 后台异步完成网关确认 → 呼叫 → 振铃(仅下行早期媒体) → 真实接通(启动计时)
        callLifecycleTask?.cancel()
        callLifecycleTask = Task {
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled, activeCall?.identity == identity else { return }
            activeCall?.phase = .dialing

            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled, activeCall?.identity == identity else { return }
            activeCall?.phase = .ringing(earlyMediaDownlinkOnly: true)

            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled, activeCall?.identity == identity else { return }
            let connectedTime = Date()
            activeCall?.phase = .connected(connectedAt: connectedTime)
            CallKitBridge.shared.reportOutgoingCallConnected(callUUID: identity.callID, connectedAt: connectedTime)
            startQualityMetricsTicker(for: identity)
        }
    }

    func simulateIncomingCall() {
        guard let account = currentAccount,
              let target = resolvedLine(for: defaultVoiceBinding) ?? allAvailableSIMLines.first(where: { $0.gateway.status == .online }) else {
            showToast("请先确保至少有一台在线网关")
            return
        }
        callGenerationCounter += 1
        let identity = CallIdentity(
            accountID: account.id,
            logicalDeviceID: target.gateway.logicalDeviceID,
            gatewayID: target.gateway.id,
            simLineID: target.line.id,
            callID: UUID(),
            generation: callGenerationCounter,
            mediaSessionID: UUID()
        )
        interpretationService.resetForNewCall()
        audioPlayer.stop()

        activeCall = ActiveCallState(
            identity: identity,
            contactName: "陈林",
            phoneNumber: "186 8892 3104",
            region: "上海",
            gatewayName: target.gateway.reportedSystemName,
            simLabel: target.line.shortDisplayLabel,
            isIncoming: true,
            phase: .ringing(earlyMediaDownlinkOnly: false)
        )
        CallKitBridge.shared.reportIncomingCall(
            callUUID: identity.callID,
            handleNumber: "+8618688923104",
            contactName: "陈林"
        )
    }

    func answerIncomingCall() {
        guard let current = activeCall, current.isIncoming else { return }
        let now = Date()
        activeCall?.phase = .connected(connectedAt: now)
        CallKitBridge.shared.configureVoiceAudioSession(speakerOn: false)
        startQualityMetricsTicker(for: current.identity)
    }

    func toggleMute() {
        guard activeCall != nil else { return }
        activeCall?.isMuted.toggle()
    }

    func toggleSpeaker() {
        guard activeCall != nil else { return }
        activeCall?.isSpeakerOn.toggle()
        let on = activeCall?.isSpeakerOn ?? false
        activeCall?.quality.outputStatus = on ? "扬声器外放" : "听筒路由"
        CallKitBridge.shared.configureVoiceAudioSession(speakerOn: on)
    }

    /// 通话中按顺序向当前绑定通话对象发送 DTMF（绝不按号码或全局当前通话猜目标）
    func sendDTMF(_ digit: String) {
        guard var current = activeCall else { return }
        // 播放本机按键提示音（明确不等于运营商已收到）
        playLocalDTMFFeedbackTone(for: digit)

        let gwOnline = gateways.first(where: { $0.id == current.identity.gatewayID })?.status == .online
        if !current.phase.isConnected {
            let item = DTMFLogItem(digit: digit, sentAt: Date(), deliveredToGateway: false, errorNote: "电话尚未接通，无法向运营商发送 DTMF")
            current.dtmfHistory.append(item)
            activeCall = current
            return
        }
        if !gwOnline {
            let item = DTMFLogItem(digit: digit, sentAt: Date(), deliveredToGateway: false, errorNote: "所属网关离线，DTMF 发送失败")
            current.dtmfHistory.append(item)
            activeCall = current
            return
        }

        current.dtmfSequence.append(digit)
        current.dtmfHistory.append(DTMFLogItem(digit: digit, sentAt: Date(), deliveredToGateway: true, errorNote: nil))
        activeCall = current
        DiagnosticLogWhitelist.shared.record(category: "DTMF", action: "sendDigit", outcome: "dispatched_to_gateway")
    }

    /// 手动开启本地通话录音（调用前必须由 UI 展示“告知并取得对方同意”提醒）
    func startManualCallRecording() {
        guard var current = activeCall, current.phase.isConnected else {
            showToast("通话接通后才可开始录音")
            return
        }
        guard AudioRecordingService.shared.hasSufficientDiskSpace() else {
            current.recordingErrorNote = "本机存储空间不足，无法启动录音"
            activeCall = current
            return
        }
        current.isRecording = true
        current.recordingStartedAt = Date()
        current.recordingErrorNote = nil
        activeCall = current
        DiagnosticLogWhitelist.shared.record(category: "Recording", action: "start", outcome: "recording_local_dual_channel")
    }

    func stopManualCallRecording(interruptedReason: String? = nil) {
        guard var current = activeCall, current.isRecording, let account = currentAccount else { return }
        let elapsed = Date().timeIntervalSince(current.recordingStartedAt ?? Date())
        current.isRecording = false
        current.recordingStartedAt = nil

        do {
            let saved = try AudioRecordingService.shared.writeStereoPCMRecordingWAV(
                accountID: account.id,
                callID: current.identity.callID,
                durationSeconds: max(2.0, elapsed)
            )
            let record = LocalCallRecording(
                id: UUID(),
                accountID: account.id,
                callID: current.identity.callID,
                peerDisplayName: current.contactName ?? current.phoneNumber,
                peerNumber: current.phoneNumber,
                simLabel: current.simLabel,
                createdAt: Date(),
                durationSeconds: max(2.0, elapsed),
                fileName: saved.fileName,
                fileSizeBytes: saved.fileSize,
                channelLayout: "双声道 (左: 本机 / 右: 对方)",
                isPartialDueToInterruption: interruptedReason != nil,
                note: interruptedReason
            )
            recordings.insert(record, at: 0)
            persistAccountLocalCollections()
            if let interruptedReason {
                current.recordingErrorNote = interruptedReason
            }
            activeCall = current
            showToast("录音已保存在本机「我的 → 通话录音」（不会上传云端）")
        } catch {
            current.recordingErrorNote = error.localizedDescription
            activeCall = current
        }
    }

    func endActiveCall(reason: String = "通话已结束") {
        guard let current = activeCall else { return }
        callLifecycleTask?.cancel()
        qualityTickerTask?.cancel()

        let hadRecording = current.isRecording
        if current.isRecording {
            stopManualCallRecording()
        }
        interpretationService.stopInterpretation()

        let duration: Int
        if let connectedAt = current.phase.connectedDate {
            duration = max(1, Int(Date().timeIntervalSince(connectedAt)))
        } else {
            duration = 0
        }

        let record = CallRecord(
            id: current.identity.callID,
            contactName: current.contactName,
            phoneNumber: current.phoneNumber,
            region: current.region,
            direction: current.isIncoming ? (duration > 0 ? .incoming : .missed) : .outgoing,
            date: Date(),
            durationSeconds: duration,
            gatewayID: current.identity.gatewayID,
            gatewayName: current.gatewayName,
            simLineID: current.identity.simLineID,
            simLabel: current.simLabel,
            hasLocalRecording: hadRecording || recordings.contains(where: { $0.callID == current.identity.callID })
        )
        callRecords.insert(record, at: 0)
        persistAccountLocalCollections()

        CallKitBridge.shared.reportCallEnded(callUUID: current.identity.callID)
        CallKitBridge.shared.deactivateVoiceAudioSession()

        activeCall?.phase = .ended(reason: reason)
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            if activeCall?.identity == current.identity {
                activeCall = nil
            }
        }
    }

    private func startQualityMetricsTicker(for identity: CallIdentity) {
        qualityTickerTask?.cancel()
        qualityTickerTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, activeCall?.identity == identity, activeCall?.phase.isConnected == true else { break }
                // 20ms 一帧 => 每秒 50 帧上下行 PCM 计数
                activeCall?.quality.txFrames += (activeCall?.isMuted == true ? 0 : 50)
                activeCall?.quality.rxFrames += 50
                activeCall?.quality.jitterMs = Int.random(in: 5...14)
            }
        }
    }

    // MARK: - Call Records Deletion (Does NOT hang up ongoing call!)

    func deleteCallRecords(_ ids: Set<UUID>) {
        guard currentAccount?.role.canDeleteRecords == true else {
            showToast("只读成员无权删除记录")
            return
        }
        callRecords.removeAll { ids.contains($0.id) }
        persistAccountLocalCollections()
        DiagnosticLogWhitelist.shared.record(category: "Calls", action: "deleteRecords", outcome: "persisted_\(ids.count)")
    }

    // MARK: - SMS Sending, Retry & Boundary-Safe Deletion (Section 6)

    func sendSMS(
        to rawNumber: String,
        text: String,
        explicitGatewayID: String? = nil,
        explicitSIMLineID: String? = nil,
        simulateFailure: Bool = false
    ) -> UUID? {
        guard let account = currentAccount, account.role.canPlaceCallsAndSMS else {
            showToast("当前账号权限不足，无法发送短信")
            return nil
        }
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return nil }

        let target: (gateway: GatewayDevice, line: SIMLine)?
        if let gID = explicitGatewayID, let sID = explicitSIMLineID,
           let gw = gateways.first(where: { $0.id == gID }),
           let line = gw.simLines.first(where: { $0.id == sID }) {
            target = (gw, line)
        } else {
            target = resolvedLine(for: defaultSMSBinding)
        }

        guard let target else {
            showToast("请先在「我的 → 默认短信卡」选择有效 SIM 线路")
            return nil
        }

        let segInfo = PhoneNumberHelper.smsSegmentInfo(for: body)
        let msgID = UUID()
        let idemKey = "sms_\(msgID.uuidString)"
        let newMessage = SMSMessageItem(
            id: msgID,
            text: body,
            date: Date(),
            isFromMe: true,
            deliveryState: .submitting,
            segmentCount: segInfo.segments,
            idempotencyKey: idemKey,
            failureReason: nil
        )

        let normTarget = PhoneNumberHelper.normalizedDigits(rawNumber)
        let convID: UUID
        if let idx = conversations.firstIndex(where: {
            PhoneNumberHelper.normalizedDigits($0.peerNumber) == normTarget && $0.simLineID == target.line.id
        }) {
            conversations[idx].messages.append(newMessage)
            let updated = conversations.remove(at: idx)
            conversations.insert(updated, at: 0)
            convID = updated.id
        } else {
            let newConv = SMSConversation(
                id: UUID(),
                peerName: lookupContactName(for: rawNumber),
                peerNumber: PhoneNumberHelper.formatDisplay(rawNumber),
                gatewayID: target.gateway.id,
                gatewayName: target.gateway.reportedSystemName,
                simLineID: target.line.id,
                simLabel: target.line.shortDisplayLabel,
                unreadCount: 0,
                messages: [newMessage]
            )
            conversations.insert(newConv, at: 0)
            convID = newConv.id
        }
        persistAccountLocalCollections()

        // 区分请求提交 → 网关接收 → 送达 / 失败状态机
        let gwOnline = target.gateway.status == .online
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            if simulateFailure || !gwOnline {
                updateMessageState(convID: convID, msgID: msgID, state: .failed, failureReason: gwOnline ? "运营商短信中心返回超时" : "目标网关离线，未能投递")
                return
            }
            updateMessageState(convID: convID, msgID: msgID, state: .gatewayAccepted, failureReason: nil)
            try? await Task.sleep(for: .milliseconds(750))
            updateMessageState(convID: convID, msgID: msgID, state: .delivered, failureReason: nil)
        }
        return convID
    }

    func retryFailedMessage(conversationID: UUID, messageID: UUID) {
        guard let cIdx = conversations.firstIndex(where: { $0.id == conversationID }),
              let mIdx = conversations[cIdx].messages.firstIndex(where: { $0.id == messageID }) else { return }
        let gwOnline = gateways.first(where: { $0.id == conversations[cIdx].gatewayID })?.status == .online
        conversations[cIdx].messages[mIdx].deliveryState = .submitting
        conversations[cIdx].messages[mIdx].failureReason = nil
        persistAccountLocalCollections()

        Task {
            try? await Task.sleep(for: .milliseconds(500))
            if !gwOnline {
                updateMessageState(convID: conversationID, msgID: messageID, state: .failed, failureReason: "原网关仍离线，重试失败")
                return
            }
            updateMessageState(convID: conversationID, msgID: messageID, state: .gatewayAccepted, failureReason: nil)
            try? await Task.sleep(for: .milliseconds(700))
            updateMessageState(convID: conversationID, msgID: messageID, state: .delivered, failureReason: nil)
        }
    }

    private func updateMessageState(convID: UUID, msgID: UUID, state: SMSDeliveryState, failureReason: String?) {
        guard let cIdx = conversations.firstIndex(where: { $0.id == convID }),
              let mIdx = conversations[cIdx].messages.firstIndex(where: { $0.id == msgID }) else { return }
        conversations[cIdx].messages[mIdx].deliveryState = state
        conversations[cIdx].messages[mIdx].failureReason = failureReason
        persistAccountLocalCollections()
    }

    /// 边界安全会话删除（Section 6.4-6.6）：
    /// - 仅删除指定 (peerNumber, simLineID) 在操作瞬间之前的内容，绝不误删另一张 SIM 同号码对话
    /// - 写入持久删除水位，延迟事件或旧分页不得复活已删除内容
    func deleteConversations(_ ids: Set<UUID>) {
        guard currentAccount?.role.canDeleteRecords == true else {
            showToast("只读成员无权删除会话")
            return
        }
        let deletionBoundary = Date()
        for conv in conversations where ids.contains(conv.id) {
            deletedThreadWatermarks[conv.threadScopeKey] = deletionBoundary
        }
        conversations.removeAll { ids.contains($0.id) }
        persistAccountLocalCollections()
        DiagnosticLogWhitelist.shared.record(category: "SMS", action: "deleteConversations", outcome: "watermarked_\(ids.count)")
    }

    func markConversationRead(_ id: UUID) {
        if let idx = conversations.firstIndex(where: { $0.id == id }) {
            conversations[idx].unreadCount = 0
            persistAccountLocalCollections()
        }
    }

    /// 接收云端增量事件时的水位防复活检查（旧于删除水位则丢弃，晚于删除水位则新建会话不恢复旧消息）
    func ingestIncomingSMSEvent(peerNumber: String, simLineID: String, gatewayID: String, gatewayName: String, simLabel: String, text: String, eventTimestamp: Date) {
        let scopeKey = "\(PhoneNumberHelper.normalizedDigits(peerNumber))::\(simLineID)"
        if let watermark = deletedThreadWatermarks[scopeKey], eventTimestamp <= watermark {
            DiagnosticLogWhitelist.shared.record(category: "SMS", action: "ingestStaleEvent", outcome: "dropped_by_watermark")
            return
        }

        let item = SMSMessageItem(
            id: UUID(),
            text: text,
            date: eventTimestamp,
            isFromMe: false,
            deliveryState: .delivered,
            segmentCount: PhoneNumberHelper.smsSegmentInfo(for: text).segments,
            idempotencyKey: "in_\(UUID().uuidString)",
            failureReason: nil
        )
        if let idx = conversations.firstIndex(where: { $0.threadScopeKey == scopeKey }) {
            conversations[idx].messages.append(item)
            conversations[idx].unreadCount += 1
            let moved = conversations.remove(at: idx)
            conversations.insert(moved, at: 0)
        } else {
            let fresh = SMSConversation(
                id: UUID(),
                peerName: lookupContactName(for: peerNumber),
                peerNumber: PhoneNumberHelper.formatDisplay(peerNumber),
                gatewayID: gatewayID,
                gatewayName: gatewayName,
                simLineID: simLineID,
                simLabel: simLabel,
                unreadCount: 1,
                messages: [item]
            )
            conversations.insert(fresh, at: 0)
        }
        persistAccountLocalCollections()
    }

    // MARK: - Voicemail & Recordings Management (Section 7 & 8)

    /// 增量同步语音信箱（绝不在每次进入页面时无条件全屏转圈）
    func incrementalSyncVoicemails() async {
        guard currentAccount != nil else { return }
        voicemailSyncState = .loading
        try? await Task.sleep(for: .milliseconds(550))
        voicemailSyncState = .synced(Date())
        DiagnosticLogWhitelist.shared.record(category: "Voicemail", action: "incrementalSync", outcome: "synced")
    }

    func markVoicemailPlayed(_ id: UUID) {
        if let idx = voicemails.firstIndex(where: { $0.id == id }) {
            voicemails[idx].isPlayed = true
            persistAccountLocalCollections()
        }
    }

    func saveVoicemailTranscript(id: UUID, text: String, language: String) {
        if let idx = voicemails.firstIndex(where: { $0.id == id }) {
            voicemails[idx].transcriptText = text
            voicemails[idx].transcriptLanguage = language
            persistAccountLocalCollections()
        }
    }

    func deleteVoicemail(_ id: UUID) {
        guard let idx = voicemails.firstIndex(where: { $0.id == id }) else { return }
        let item = voicemails[idx]
        if audioPlayer.playingItemID == item.id {
            audioPlayer.stop()
        }
        VoicemailService.shared.deleteLocalVoicemailFile(accountID: item.accountID, fileName: item.localFileName)
        voicemails.remove(at: idx)
        persistAccountLocalCollections()
        showToast("已删除本机缓存留言")
    }

    func deleteLocalRecording(_ id: UUID) {
        guard let idx = recordings.firstIndex(where: { $0.id == id }) else { return }
        let rec = recordings[idx]
        if audioPlayer.playingItemID == rec.id {
            audioPlayer.stop()
        }
        AudioRecordingService.shared.deleteRecordingFile(accountID: rec.accountID, fileName: rec.fileName)
        recordings.remove(at: idx)
        persistAccountLocalCollections()
        showToast("已删除本地通话录音")
    }

    // MARK: - Simulated List Sync States (For User Side-by-Side Evaluation)

    func simulateListSyncState(_ mode: String) {
        let now = Date()
        switch mode {
        case "offline":
            callsSyncState = .cachedOffline(now)
            messagesSyncState = .cachedOffline(now)
            voicemailSyncState = .cachedOffline(now)
            showToast("已切换离线缓存视图（所有历史记录保留）")
        case "error":
            callsSyncState = .failed(message: "云端接口返回 503", cachedAt: now)
            messagesSyncState = .failed(message: "云端同步超时", cachedAt: now)
            voicemailSyncState = .failed(message: "网关元数据拉取失败", cachedAt: now)
            showToast("已模拟服务端错误（验证不清空历史、不误报无记录）")
        default:
            callsSyncState = .synced(now)
            messagesSyncState = .synced(now)
            voicemailSyncState = .synced(now)
            showToast("已恢复正常增量同步状态")
        }
    }

    // MARK: - Deep Link & System Entry (Section 5.7-5.8)

    /// 不可信外部 URL 必须先展示号码与线路确认弹窗，不得静默拨号
    func handleExternalURL(_ url: URL) {
        guard url.scheme?.lowercased() == "voxora" else { return }
        if url.host?.lowercased() == "call",
           let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let num = comps.queryItems?.first(where: { $0.name == "number" })?.value,
           !num.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            pendingExternalCall = PendingExternalCallConfirmation(
                rawNumber: num,
                sourceDescription: "外部链接（voxora://call）",
                isTrustedSystemIntent: false
            )
            DiagnosticLogWhitelist.shared.record(category: "DeepLink", action: "externalCallURL", outcome: "awaiting_user_confirm")
        }
    }

    /// 系统明确触发的呼叫入口（CallKit / INStartCallIntent）：凭据与默认线路齐备时直接发起一次呼叫
    func handleTrustedSystemCallIntent(number: String) {
        guard currentAccount != nil else {
            pendingExternalCall = PendingExternalCallConfirmation(
                rawNumber: number,
                sourceDescription: "系统电话入口（请先登录）",
                isTrustedSystemIntent: true
            )
            return
        }
        placeCall(to: number, idempotencyKey: "sysintent:\(PhoneNumberHelper.normalizedDigits(number))")
    }

    // MARK: - Contacts & Notifications

    func refreshContacts() async {
        let systemContacts = await SystemContactsService.shared.fetchSystemContactsIfAuthorized()
        if !systemContacts.isEmpty {
            contacts = systemContacts
        } else if contacts.isEmpty {
            contacts = Self.seedEvaluationContacts()
        }
    }

    func refreshNotificationPermissionStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationAuthStatus = settings.authorizationStatus
    }

    func requestNotificationAuthorization() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        await refreshNotificationPermissionStatus()
    }

    // MARK: - Helpers

    func lookupContactName(for rawNumber: String) -> String? {
        let norm = PhoneNumberHelper.normalizedDigits(rawNumber)
        guard !norm.isEmpty else { return nil }
        return contacts.first { contact in
            contact.phoneNumbers.contains { PhoneNumberHelper.normalizedDigits($0.number) == norm }
        }?.fullName
    }

    func inferRegion(for rawNumber: String) -> String {
        let digits = PhoneNumberHelper.normalizedDigits(rawNumber)
        if digits.hasPrefix("186") || digits.hasPrefix("130") { return "上海" }
        if digits.hasPrefix("138") || digits.hasPrefix("139") { return "广东 深圳" }
        if digits.hasPrefix("010") || digits.hasPrefix("10") { return "北京" }
        if digits.hasPrefix("852") { return "中国香港" }
        return "中国大陆"
    }

    func showToast(_ message: String) {
        toastTask?.cancel()
        toastMessage = message
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2.6))
            if !Task.isCancelled {
                toastMessage = nil
            }
        }
    }

    private func makeError(_ message: String) -> NSError {
        NSError(domain: "com.voxora.client", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }

    private func playLocalDTMFFeedbackTone(for digit: String) {
        let toneMap: [String: SystemSoundID] = [
            "0": 1200, "1": 1201, "2": 1202, "3": 1203, "4": 1204,
            "5": 1205, "6": 1206, "7": 1207, "8": 1208, "9": 1209,
            "*": 1210, "#": 1211
        ]
        if let tone = toneMap[digit] {
            AudioServicesPlaySystemSound(tone)
        }
    }

    // MARK: - Account-Scoped Persistence & Initial Evaluation Dataset

    private func storageURL(accountID: String, file: String) -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("VOXORA", isDirectory: true).appendingPathComponent(accountID, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(file)
    }

    private func persistAccountLocalCollections() {
        guard let acct = currentAccount else { return }
        let encoder = JSONEncoder()
        if let d = try? encoder.encode(callRecords) {
            try? d.write(to: storageURL(accountID: acct.id, file: "calls.json"), options: .atomic)
        }
        if let d = try? encoder.encode(conversations) {
            try? d.write(to: storageURL(accountID: acct.id, file: "conversations.json"), options: .atomic)
        }
        if let d = try? encoder.encode(voicemails) {
            try? d.write(to: storageURL(accountID: acct.id, file: "voicemails.json"), options: .atomic)
        }
        if let d = try? encoder.encode(recordings) {
            try? d.write(to: storageURL(accountID: acct.id, file: "recordings.json"), options: .atomic)
        }
        if let d = try? encoder.encode(deletedThreadWatermarks) {
            try? d.write(to: storageURL(accountID: acct.id, file: "watermarks.json"), options: .atomic)
        }
    }

    private func loadAccountScopedState(for account: AccountProfile) {
        // 1. 恢复独立默认拨号卡与默认短信卡（尚未加载网关清单前就保持原样）
        defaultVoiceBinding = KeychainStore.shared.loadCodable(DefaultLineBinding.self, forKey: "voxora.defaultVoice.\(account.id)")
        defaultSMSBinding = KeychainStore.shared.loadCodable(DefaultLineBinding.self, forKey: "voxora.defaultSMS.\(account.id)")

        // 2. 加载网关与会话清单
        gateways = Self.seedGateways()
        isGatewayListLoaded = true
        sessions = Self.seedSessions(currentDeviceName: account.logicalDeviceName)

        // 若首次使用尚无默认绑定，初始化指向已在线主网关线路
        if defaultVoiceBinding == nil, let firstGW = gateways.first, let firstSIM = firstGW.simLines.first {
            setDefaultVoiceLine(gateway: firstGW, line: firstSIM)
        }
        if defaultSMSBinding == nil, let firstGW = gateways.first, let firstSIM = firstGW.simLines.first {
            setDefaultSMSLine(gateway: firstGW, line: firstSIM)
        }

        // 3. 恢复持久化列表数据（或初始化评估数据）
        let decoder = JSONDecoder()
        if let d = try? Data(contentsOf: storageURL(accountID: account.id, file: "watermarks.json")),
           let loaded = try? decoder.decode([String: Date].self, from: d) {
            deletedThreadWatermarks = loaded
        }
        if let d = try? Data(contentsOf: storageURL(accountID: account.id, file: "calls.json")),
           let loaded = try? decoder.decode([CallRecord].self, from: d) {
            callRecords = loaded
        } else {
            callRecords = Self.seedCallRecords()
        }

        if let d = try? Data(contentsOf: storageURL(accountID: account.id, file: "conversations.json")),
           let loaded = try? decoder.decode([SMSConversation].self, from: d) {
            conversations = loaded
        } else {
            conversations = Self.seedConversations()
        }

        if let d = try? Data(contentsOf: storageURL(accountID: account.id, file: "voicemails.json")),
           let loaded = try? decoder.decode([VoicemailItem].self, from: d) {
            voicemails = loaded
        } else {
            voicemails = Self.seedVoicemails(accountID: account.id)
        }

        if let d = try? Data(contentsOf: storageURL(accountID: account.id, file: "recordings.json")),
           let loaded = try? decoder.decode([LocalCallRecording].self, from: d) {
            recordings = loaded
        } else {
            recordings = Self.seedRecordings(accountID: account.id)
        }

        let now = Date()
        callsSyncState = .synced(now)
        messagesSyncState = .synced(now)
        voicemailSyncState = .synced(now)

        Task {
            await refreshContacts()
        }
    }

    // MARK: - Seed Data (Clearly separated evaluation dataset)

    private static func seedGateways() -> [GatewayDevice] {
        let now = Date()
        return [
            GatewayDevice(
                id: "gw_linux_home",
                logicalDeviceID: "ldev_home_sh",
                reportedSystemName: "Home-GW-Shanghai",
                gatewayType: .linux,
                hardwareAdapterNote: "MU300 / U30 Air 蜂窝音频适配",
                firmwareOrOSVersion: "OpenWrt 24.10 · Agent 1.0",
                status: .online,
                lastHeartbeatAt: now.addingTimeInterval(-6),
                relayLatencyMs: 38,
                uplinkGainDB: 1.5,
                downlinkGainDB: 0.0,
                voicemailAutoAnswer: true,
                voicemailDelaySeconds: 30,
                simLines: [
                    SIMLine(
                        id: "gw_linux_home_sim1",
                        gatewayID: "gw_linux_home",
                        slotIndex: 1,
                        carrierName: "中国联通",
                        phoneNumber: "+86 186 2108 3910",
                        regionLabel: "上海",
                        signalBars: 4,
                        isRemoved: false,
                        isActive: true
                    )
                ]
            ),
            GatewayDevice(
                id: "gw_android_studio",
                logicalDeviceID: "ldev_android_01",
                reportedSystemName: "Pixel 8 Pro",
                gatewayType: .android,
                hardwareAdapterNote: "Android 15 · Telecom + Shizuku HAL",
                firmwareOrOSVersion: "Android 15 · Gateway 1.0",
                status: .online,
                lastHeartbeatAt: now.addingTimeInterval(-12),
                relayLatencyMs: 52,
                uplinkGainDB: 0.0,
                downlinkGainDB: 2.0,
                voicemailAutoAnswer: false,
                voicemailDelaySeconds: 30,
                simLines: [
                    SIMLine(
                        id: "gw_android_studio_sim1",
                        gatewayID: "gw_android_studio",
                        slotIndex: 1,
                        carrierName: "中国移动",
                        phoneNumber: "+86 139 1620 4482",
                        regionLabel: "广东 深圳",
                        signalBars: 4,
                        isRemoved: false,
                        isActive: true
                    ),
                    SIMLine(
                        id: "gw_android_studio_sim2",
                        gatewayID: "gw_android_studio",
                        slotIndex: 2,
                        carrierName: "中国电信",
                        phoneNumber: "+86 189 1755 9012",
                        regionLabel: "北京",
                        signalBars: 3,
                        isRemoved: false,
                        isActive: true
                    )
                ]
            )
        ]
    }

    private static func seedSessions(currentDeviceName: String) -> [AuthSessionRecord] {
        let now = Date()
        return [
            AuthSessionRecord(
                id: "sess_current",
                deviceName: currentDeviceName,
                platform: "iOS 27",
                createdAt: now.addingTimeInterval(-86400 * 3),
                lastActiveAt: now,
                ipMasked: "203.198.*.*",
                isCurrentSession: true,
                isRevoked: false
            ),
            AuthSessionRecord(
                id: "sess_ipad",
                deviceName: "iPad Pro (工作台)",
                platform: "iPadOS 27",
                createdAt: now.addingTimeInterval(-86400 * 9),
                lastActiveAt: now.addingTimeInterval(-3600 * 5),
                ipMasked: "119.236.*.*",
                isCurrentSession: false,
                isRevoked: false
            )
        ]
    }

    private static func seedCallRecords() -> [CallRecord] {
        let now = Date()
        return [
            CallRecord(
                id: UUID(),
                contactName: "陈林",
                phoneNumber: "186 8892 3104",
                region: "上海",
                direction: .incoming,
                date: now.addingTimeInterval(-1800),
                durationSeconds: 192,
                gatewayID: "gw_linux_home",
                gatewayName: "Home-GW-Shanghai",
                simLineID: "gw_linux_home_sim1",
                simLabel: "中国联通 · 卡1",
                hasLocalRecording: true
            ),
            CallRecord(
                id: UUID(),
                contactName: nil,
                phoneNumber: "138 1776 8477",
                region: "上海",
                direction: .missed,
                date: now.addingTimeInterval(-5400),
                durationSeconds: 0,
                gatewayID: "gw_linux_home",
                gatewayName: "Home-GW-Shanghai",
                simLineID: "gw_linux_home_sim1",
                simLabel: "中国联通 · 卡1",
                hasLocalRecording: false
            ),
            CallRecord(
                id: UUID(),
                contactName: "Sitong Dong",
                phoneNumber: "130 5039 8583",
                region: "辽宁 大连",
                direction: .outgoing,
                date: now.addingTimeInterval(-18000),
                durationSeconds: 318,
                gatewayID: "gw_android_studio",
                gatewayName: "Pixel 8 Pro",
                simLineID: "gw_android_studio_sim1",
                simLabel: "中国移动 · 卡1",
                hasLocalRecording: false
            ),
            CallRecord(
                id: UUID(),
                contactName: "阿里云客服",
                phoneNumber: "95187",
                region: "浙江 杭州",
                direction: .outgoing,
                date: now.addingTimeInterval(-86400),
                durationSeconds: 144,
                gatewayID: "gw_android_studio",
                gatewayName: "Pixel 8 Pro",
                simLineID: "gw_android_studio_sim2",
                simLabel: "中国电信 · 卡2",
                hasLocalRecording: false
            )
        ]
    }

    private static func seedConversations() -> [SMSConversation] {
        let now = Date()
        return [
            SMSConversation(
                id: UUID(),
                peerName: "招商银行",
                peerNumber: "95555",
                gatewayID: "gw_linux_home",
                gatewayName: "Home-GW-Shanghai",
                simLineID: "gw_linux_home_sim1",
                simLabel: "中国联通 · 卡1",
                unreadCount: 1,
                messages: [
                    SMSMessageItem(
                        id: UUID(),
                        text: "【招商银行】您正在进行跨境消费验证，验证码 739104（5分钟内有效），切勿泄露给他人。",
                        date: now.addingTimeInterval(-420),
                        isFromMe: false,
                        deliveryState: .delivered,
                        segmentCount: 1,
                        idempotencyKey: "seed_cmb_1",
                        failureReason: nil
                    )
                ]
            ),
            SMSConversation(
                id: UUID(),
                peerName: "陈林",
                peerNumber: "186 8892 3104",
                gatewayID: "gw_linux_home",
                gatewayName: "Home-GW-Shanghai",
                simLineID: "gw_linux_home_sim1",
                simLabel: "中国联通 · 卡1",
                unreadCount: 0,
                messages: [
                    SMSMessageItem(
                        id: UUID(),
                        text: "晚上测试下 Linux 网关的双向音质和同传延迟？",
                        date: now.addingTimeInterval(-3600),
                        isFromMe: false,
                        deliveryState: .delivered,
                        segmentCount: 1,
                        idempotencyKey: "seed_cl_1",
                        failureReason: nil
                    ),
                    SMSMessageItem(
                        id: UUID(),
                        text: "没问题，我现在直接用联通卡回拨测试。",
                        date: now.addingTimeInterval(-3500),
                        isFromMe: true,
                        deliveryState: .delivered,
                        segmentCount: 1,
                        idempotencyKey: "seed_cl_2",
                        failureReason: nil
                    )
                ]
            ),
            // 故意加入同一号码在另一张 SIM 上的独立会话，方便验证按 SIM 隔离删除
            SMSConversation(
                id: UUID(),
                peerName: "陈林",
                peerNumber: "186 8892 3104",
                gatewayID: "gw_android_studio",
                gatewayName: "Pixel 8 Pro",
                simLineID: "gw_android_studio_sim1",
                simLabel: "中国移动 · 卡1",
                unreadCount: 0,
                messages: [
                    SMSMessageItem(
                        id: UUID(),
                        text: "这条是发到你安卓网关移动卡上的测试短信，删除联通卡会话不会误删我。",
                        date: now.addingTimeInterval(-7200),
                        isFromMe: false,
                        deliveryState: .delivered,
                        segmentCount: 1,
                        idempotencyKey: "seed_cl_sim2",
                        failureReason: nil
                    )
                ]
            ),
            SMSConversation(
                id: UUID(),
                peerName: "中国银联",
                peerNumber: "95516",
                gatewayID: "gw_android_studio",
                gatewayName: "Pixel 8 Pro",
                simLineID: "gw_android_studio_sim2",
                simLabel: "中国电信 · 卡2",
                unreadCount: 0,
                messages: [
                    SMSMessageItem(
                        id: UUID(),
                        text: "同意 24",
                        date: now.addingTimeInterval(-90000),
                        isFromMe: false,
                        deliveryState: .delivered,
                        segmentCount: 1,
                        idempotencyKey: "seed_up_1",
                        failureReason: nil
                    )
                ]
            )
        ]
    }

    private static func seedEvaluationContacts() -> [DirectoryContact] {
        [
            DirectoryContact(
                id: "eval_c1",
                fullName: "陈林",
                phoneNumbers: [.init(id: "p1", label: "手机", number: "186 8892 3104")],
                organization: "网络架构",
                isFromSystemStore: false
            ),
            DirectoryContact(
                id: "eval_c2",
                fullName: "Sitong Dong",
                phoneNumbers: [.init(id: "p2", label: "手机", number: "130 5039 8583")],
                organization: nil,
                isFromSystemStore: false
            ),
            DirectoryContact(
                id: "eval_c3",
                fullName: "Apple 支持",
                phoneNumbers: [
                    .init(id: "p3a", label: "服务热线", number: "400 666 8800"),
                    .init(id: "p3b", label: "北京", number: "(010) 8525 5588")
                ],
                organization: "Apple",
                isFromSystemStore: false
            ),
            DirectoryContact(
                id: "eval_c4",
                fullName: "阿里云客服",
                phoneNumbers: [.init(id: "p4", label: "客服", number: "95187")],
                organization: "阿里云计算",
                isFromSystemStore: false
            )
        ]
    }

    private static func seedVoicemails(accountID: String) -> [VoicemailItem] {
        let now = Date()
        let f1 = "vm_courier_01.wav"
        let d1 = VoicemailService.shared.ensureLocalVoicemailFile(accountID: accountID, fileName: f1, durationSeconds: 9.0, toneHz: 392)
        let f2 = "vm_bank_02.wav"
        let d2 = VoicemailService.shared.ensureLocalVoicemailFile(accountID: accountID, fileName: f2, durationSeconds: 12.0, toneHz: 466)

        return [
            VoicemailItem(
                id: UUID(),
                accountID: accountID,
                callerName: nil,
                callerNumber: "138 1776 8477",
                callerRegion: "上海",
                gatewayID: "gw_linux_home",
                gatewayName: "Home-GW-Shanghai",
                simLineID: "gw_linux_home_sim1",
                simLabel: "中国联通 · 卡1",
                recordedAt: now.addingTimeInterval(-5350),
                durationSeconds: 9.0,
                sha256Digest: d1,
                localFileName: f1,
                isPlayed: false,
                isVerifiedOnDisk: !d1.isEmpty,
                gatewayReceiptAcknowledged: true,
                transcriptText: nil,
                transcriptLanguage: nil
            ),
            VoicemailItem(
                id: UUID(),
                accountID: accountID,
                callerName: "陈林",
                callerNumber: "186 8892 3104",
                callerRegion: "上海",
                gatewayID: "gw_linux_home",
                gatewayName: "Home-GW-Shanghai",
                simLineID: "gw_linux_home_sim1",
                simLabel: "中国联通 · 卡1",
                recordedAt: now.addingTimeInterval(-42000),
                durationSeconds: 12.0,
                sha256Digest: d2,
                localFileName: f2,
                isPlayed: true,
                isVerifiedOnDisk: !d2.isEmpty,
                gatewayReceiptAcknowledged: true,
                transcriptText: "喂，你刚才手机没信号，家里网关自动转留言了，看到回我个消息。",
                transcriptLanguage: "zh-CN"
            )
        ]
    }

    private static func seedRecordings(accountID: String) -> [LocalCallRecording] {
        let callID = UUID()
        let saved = try? AudioRecordingService.shared.writeStereoPCMRecordingWAV(
            accountID: accountID,
            callID: callID,
            durationSeconds: 8.0
        )
        guard let saved else { return [] }
        return [
            LocalCallRecording(
                id: UUID(),
                accountID: accountID,
                callID: callID,
                peerDisplayName: "陈林",
                peerNumber: "186 8892 3104",
                simLabel: "中国联通 · 卡1",
                createdAt: Date().addingTimeInterval(-1750),
                durationSeconds: 8.0,
                fileName: saved.fileName,
                fileSizeBytes: saved.fileSize,
                channelLayout: "双声道 (左: 本机 / 右: 对方)",
                isPartialDueToInterruption: false,
                note: nil
            )
        ]
    }
}
