import Foundation
import SwiftUI

// MARK: - Appearance & App State

enum AppThemePreference: String, CaseIterable, Identifiable, Codable {
    case system = "跟随系统"
    case light = "浅色"
    case dark = "深色"

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum MainTab: Hashable {
    case calls
    case contacts
    case keypad
    case messages
    case me
}

/// 真实列表数据同步状态（服务端错误或离线绝不清空本地已缓存历史）
enum ListSyncState: Equatable {
    case loading
    case synced(Date)
    case cachedOffline(Date)
    case failed(message: String, cachedAt: Date?)

    var statusBannerText: String? {
        switch self {
        case .loading:
            return "正在与云端增量同步…"
        case .synced:
            return nil
        case .cachedOffline:
            return "当前离线，正在展示本机已缓存记录"
        case .failed(let message, _):
            return "同步失败：\(message)（已保留本地历史）"
        }
    }

    var isWarning: Bool {
        switch self {
        case .cachedOffline, .failed: return true
        case .loading, .synced: return false
        }
    }
}

// MARK: - Account, Member Role & Sessions (Section 3 & 10)

enum MemberRole: String, Codable, CaseIterable {
    case admin = "账号管理员"
    case operatorMember = "普通操作成员"
    case readOnly = "只读成员"

    var canApproveGateway: Bool { self == .admin }
    var canPlaceCallsAndSMS: Bool { self == .admin || self == .operatorMember }
    var canDeleteRecords: Bool { self == .admin || self == .operatorMember }
    var canRevokeSessions: Bool { self == .admin }
    var canAckVoicemailDelete: Bool { self == .admin || self == .operatorMember }
}

struct AccountProfile: Codable, Equatable, Identifiable {
    let id: String
    let accountEmail: String
    let displayName: String
    let role: MemberRole
    let logicalDeviceID: String
    let logicalDeviceName: String
    let totpEnabled: Bool
    let serverEndpoint: String
    let isEvaluationSandbox: Bool
}

struct AuthSessionRecord: Identifiable, Codable, Equatable {
    let id: String
    let deviceName: String
    let platform: String
    let createdAt: Date
    let lastActiveAt: Date
    let ipMasked: String
    let isCurrentSession: Bool
    var isRevoked: Bool
}

// MARK: - Gateways & SIM Lines (Section 1, 3, 4)

enum GatewayType: String, Codable {
    case android = "安卓网关"
    case linux = "Linux 网关"

    var symbolName: String {
        switch self {
        case .android: return "smartphone"
        case .linux: return "cpu"
        }
    }
}

enum GatewayStatus: String, Codable {
    case online = "在线"
    case offline = "离线"
    case revoked = "已撤销授权"
    case replaced = "已被新设备替换"

    var color: Color {
        switch self {
        case .online: return .green
        case .offline: return .orange
        case .revoked, .replaced: return .red
        }
    }
}

struct SIMLine: Identifiable, Codable, Hashable {
    let id: String              // 稳定线路 ID（绑定账号/逻辑设备/网关/卡槽）
    let gatewayID: String
    let slotIndex: Int          // 1 或 2
    let carrierName: String     // 如 "中国联通" / "中国电信"
    let phoneNumber: String     // E.164 或国内号码
    let regionLabel: String
    let signalBars: Int         // 0...4
    var isRemoved: Bool         // 仅在网关确认拔卡/移除时为 true
    var isActive: Bool

    var shortDisplayLabel: String {
        "\(carrierName) · 卡\(slotIndex)"
    }
}

struct GatewayDevice: Identifiable, Codable, Hashable {
    let id: String
    let logicalDeviceID: String
    let reportedSystemName: String      // 取自设备上报真实系统名，不将硬件型号写死为产品名
    let gatewayType: GatewayType        // 统一“安卓网关”或“Linux 网关”
    let hardwareAdapterNote: String     // 如 "MU300 / U30 Air 适配" 或 "Pixel 8 Android 15 + Shizuku"
    let firmwareOrOSVersion: String
    var status: GatewayStatus
    var lastHeartbeatAt: Date
    var relayLatencyMs: Int
    var uplinkGainDB: Double
    var downlinkGainDB: Double
    var voicemailAutoAnswer: Bool
    var voicemailDelaySeconds: Int      // 15, 20, 30, 45, 60
    var simLines: [SIMLine]
}

/// 独立保存的默认线路绑定（账号 + 逻辑设备 + 网关 + 实际线路）
struct DefaultLineBinding: Codable, Equatable {
    let accountID: String
    let logicalDeviceID: String
    let gatewayID: String
    let simLineID: String
    let cachedCarrierName: String
    let cachedGatewayName: String
}

// MARK: - Call Identity, Lifecycle & Quality (Section 5 & 7)

/// 每通电话与媒体流的唯一强绑定身份，禁止按号码/时间猜目标
struct CallIdentity: Codable, Hashable {
    let accountID: String
    let logicalDeviceID: String
    let gatewayID: String
    let simLineID: String
    let callID: UUID
    let generation: Int
    let mediaSessionID: UUID
}

enum CallLifecyclePhase: Equatable {
    case preparing
    case dialing
    case ringing(earlyMediaDownlinkOnly: Bool)
    case connected(connectedAt: Date)
    case ending
    case ended(reason: String)

    var statusDisplayText: String {
        switch self {
        case .preparing: return "准备呼叫…"
        case .dialing: return "正在呼叫…"
        case .ringing(let early): return early ? "对方振铃中" : "正在振铃…"
        case .connected: return "通话中"
        case .ending: return "正在挂断…"
        case .ended(let reason): return reason
        }
    }

    var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }

    var connectedDate: Date? {
        if case .connected(let date) = self { return date }
        return nil
    }
}

struct CallQualityMetrics: Equatable {
    var codecFormat: String = "PCM 8kHz · 16-bit Mono · 20ms"
    var firstAudioMs: Int = 148
    var rttMs: Int = 46
    var jitterMs: Int = 9
    var txFrames: Int = 0
    var rxFrames: Int = 0
    var droppedFrames: Int = 0
    var captureStatus: String = "正常运行"
    var outputStatus: String = "听筒路由"
    var mediaEncryptionNote: String = "ChaCha20-Poly1305（按通话代次派生；云端中继不持端侧录音，媒体密钥边界见架构文档）"
    var anomalyMessage: String? = nil
}

struct DTMFLogItem: Identifiable, Equatable {
    let id = UUID()
    let digit: String
    let sentAt: Date
    let deliveredToGateway: Bool
    let errorNote: String?
}

struct ActiveCallState: Equatable {
    let identity: CallIdentity
    let contactName: String?        // 有通讯录名称则单独展示，且保留号码独立显示
    let phoneNumber: String
    let region: String
    let gatewayName: String
    let simLabel: String
    let isIncoming: Bool
    var phase: CallLifecyclePhase
    var isMuted: Bool = false
    var isSpeakerOn: Bool = false
    var showDTMFKeypad: Bool = false
    var dtmfSequence: String = ""
    var dtmfHistory: [DTMFLogItem] = []
    var isRecording: Bool = false
    var recordingStartedAt: Date? = nil
    var recordingErrorNote: String? = nil
    var quality: CallQualityMetrics = CallQualityMetrics()
}

// MARK: - Call History (Section 5 & 6)

enum CallDirection: String, Codable {
    case incoming = "呼入"
    case outgoing = "呼出"
    case missed = "未接"
}

struct CallRecord: Identifiable, Codable, Hashable {
    let id: UUID
    let contactName: String?
    let phoneNumber: String
    let region: String
    let direction: CallDirection
    let date: Date
    let durationSeconds: Int
    let gatewayID: String
    let gatewayName: String
    let simLineID: String
    let simLabel: String
    let hasLocalRecording: Bool

    var primaryTitle: String {
        if let contactName, !contactName.isEmpty { return contactName }
        return phoneNumber
    }

    var formattedDuration: String {
        guard durationSeconds > 0 else { return direction == .missed ? "未接听" : "0 秒" }
        let m = durationSeconds / 60
        let s = durationSeconds % 60
        return m > 0 ? "\(m)分\(s)秒" : "\(s)秒"
    }
}

// MARK: - Contacts (Section 4 & 5)

struct DirectoryContact: Identifiable, Hashable {
    let id: String
    let fullName: String
    let phoneNumbers: [LabeledPhone]
    let organization: String?
    let isFromSystemStore: Bool

    struct LabeledPhone: Identifiable, Hashable {
        let id: String
        let label: String
        let number: String
    }

    var primaryNumber: String {
        phoneNumbers.first?.number ?? ""
    }

    var sortSectionKey: String {
        let trimmed = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return "#" }
        let mutable = NSMutableString(string: String(first)) as CFMutableString
        CFStringTransform(mutable, nil, kCFStringTransformToLatin, false)
        CFStringTransform(mutable, nil, kCFStringTransformStripCombiningMarks, false)
        let latin = (mutable as String).uppercased()
        if let scalar = latin.first, scalar >= "A" && scalar <= "Z" {
            return String(scalar)
        }
        return "#"
    }
}

// MARK: - Messages & Boundary-Safe Deletion (Section 6)

enum SMSDeliveryState: String, Codable {
    case submitting = "正在提交"
    case gatewayAccepted = "网关已接收"
    case delivered = "已送达"
    case failed = "发送失败"
}

struct SMSMessageItem: Identifiable, Codable, Hashable {
    let id: UUID
    let text: String
    let date: Date
    let isFromMe: Bool
    var deliveryState: SMSDeliveryState
    let segmentCount: Int
    let idempotencyKey: String
    var failureReason: String?
}

struct SMSConversation: Identifiable, Codable, Hashable {
    let id: UUID
    let peerName: String?
    let peerNumber: String
    let gatewayID: String
    let gatewayName: String
    let simLineID: String
    let simLabel: String
    var unreadCount: Int
    var messages: [SMSMessageItem]

    var displayTitle: String {
        if let peerName, !peerName.isEmpty { return peerName }
        return peerNumber
    }

    var latestMessage: SMSMessageItem? {
        messages.last
    }

    /// 按 (peerNumber, simLineID) 隔离的会话唯一键，确保删除不影响另一张 SIM 同号码对话
    var threadScopeKey: String {
        "\(PhoneNumberHelper.normalizedDigits(peerNumber))::\(simLineID)"
    }
}

// MARK: - Local Call Recordings (Section 7)

struct LocalCallRecording: Identifiable, Codable, Hashable {
    let id: UUID
    let accountID: String
    let callID: UUID
    let peerDisplayName: String
    let peerNumber: String
    let simLabel: String
    let createdAt: Date
    let durationSeconds: TimeInterval
    let fileName: String
    let fileSizeBytes: Int64
    let channelLayout: String       // "双声道 (左: 本机 / 右: 对方)"
    let isPartialDueToInterruption: Bool
    let note: String?
}

// MARK: - Simultaneous Interpretation (Section 7)

enum InterpretationLanguage: String, CaseIterable, Identifiable, Codable {
    case zhCN = "zh-CN"
    case enUS = "en-US"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .zhCN: return "中文"
        case .enUS: return "English"
        }
    }
}

struct InterpretationEntry: Identifiable, Equatable {
    let id = UUID()
    let timestamp: Date
    let isLocalSpeaker: Bool
    let sourceLanguage: InterpretationLanguage
    let targetLanguage: InterpretationLanguage
    let originalText: String
    let translatedText: String
    var wasPlayedOrInjected: Bool
}

// MARK: - Voicemail & Speech-to-Text (Section 8)

struct VoicemailItem: Identifiable, Codable, Hashable {
    let id: UUID
    let accountID: String
    let callerName: String?
    let callerNumber: String
    let callerRegion: String
    let gatewayID: String
    let gatewayName: String
    let simLineID: String
    let simLabel: String
    let recordedAt: Date
    let durationSeconds: TimeInterval
    let sha256Digest: String
    let localFileName: String
    var isPlayed: Bool
    var isVerifiedOnDisk: Bool
    var gatewayReceiptAcknowledged: Bool
    var transcriptText: String?
    var transcriptLanguage: String?
}

// MARK: - Deep Link Confirmation (Section 5.8)

struct PendingExternalCallConfirmation: Identifiable, Equatable {
    let id = UUID()
    let rawNumber: String
    let sourceDescription: String
    let isTrustedSystemIntent: Bool
}

// MARK: - Phone Helpers

enum PhoneNumberHelper {
    static func normalizedDigits(_ raw: String) -> String {
        let digits = raw.filter(\.isNumber)
        if digits.hasPrefix("86") && digits.count > 11 {
            return String(digits.dropFirst(2))
        }
        return digits
    }

    static func formatDisplay(_ raw: String) -> String {
        let digits = raw.filter { $0.isNumber || $0 == "+" }
        let pure = digits.filter(\.isNumber)
        if pure.count == 11 && pure.hasPrefix("1") && !digits.hasPrefix("+") {
            let p1 = pure.prefix(3)
            let p2 = pure.dropFirst(3).prefix(4)
            let p3 = pure.suffix(4)
            return "\(p1) \(p2) \(p3)"
        }
        return raw
    }

    /// 短信长短信分段计算（含中文/非 ASCII 用 UCS-2: 70/67；纯 ASCII 用 GSM-7: 160/153）
    static func smsSegmentInfo(for text: String) -> (chars: Int, segments: Int, encoding: String) {
        let count = text.count
        guard count > 0 else { return (0, 1, "GSM-7") }
        let isASCII = text.unicodeScalars.allSatisfy { $0.value <= 0x7F }
        if isASCII {
            let segments = count <= 160 ? 1 : Int(ceil(Double(count) / 153.0))
            return (count, segments, "GSM-7")
        } else {
            let segments = count <= 70 ? 1 : Int(ceil(Double(count) / 67.0))
            return (count, segments, "UCS-2")
        }
    }
}

enum TimeFormatHelper {
    private static let timeOnly: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private static let monthDay: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "M月d日"
        return f
    }()

    private static let fullDateTime: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy年M月d日 HH:mm"
        return f
    }()

    static func shortLabel(for date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) {
            return timeOnly.string(from: date)
        }
        if cal.isDateInYesterday(date) {
            return "昨天"
        }
        return monthDay.string(from: date)
    }

    static func detailLabel(for date: Date) -> String {
        fullDateTime.string(from: date)
    }

    static func timerString(seconds: Int) -> String {
        let safe = max(0, seconds)
        let h = safe / 3600
        let m = (safe % 3600) / 60
        let s = safe % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }
}
