import Foundation
import SwiftUI

// MARK: - Navigation Tabs

enum AppTab: Hashable {
    case calls
    case messages
    case contacts
    case keypad
    case search
}

// MARK: - Contact Model

struct LabeledPhoneNumber: Identifiable, Hashable {
    let id: UUID
    var label: String
    var number: String

    init(id: UUID = UUID(), label: String = "手机", number: String) {
        self.id = id
        self.label = label
        self.number = number
    }
}

struct ContactListFilter: Identifiable, Hashable {
    enum Kind: String, Hashable {
        case all
        case container
        case group
    }

    let id: String
    let name: String
    let kind: Kind
    let memberKeys: Set<String>
    let count: Int
}

struct PhoneContact: Identifiable, Hashable {
    let id: UUID
    let systemIdentifier: String?
    var name: String
    var givenName: String?
    var familyName: String?
    var phoneNumber: String
    var phoneNumbers: [LabeledPhoneNumber]
    var email: String?
    var region: String
    var company: String?
    var avatarInitials: String
    var avatarSymbol: String?
    var avatarImageData: Data?
    var avatarHue: AvatarStyle
    var isFavorite: Bool
    var groupName: String
    var notes: String
    let sortKey: String
    let resolvedMonogram: String
    let t9SearchKey: String

    init(
        id: UUID = UUID(),
        systemIdentifier: String? = nil,
        name: String,
        givenName: String? = nil,
        familyName: String? = nil,
        phoneNumber: String,
        phoneNumbers: [LabeledPhoneNumber]? = nil,
        email: String? = nil,
        region: String = "",
        company: String? = nil,
        avatarInitials: String,
        avatarSymbol: String? = nil,
        avatarImageData: Data? = nil,
        avatarHue: AvatarStyle = .slate,
        isFavorite: Bool = false,
        groupName: String = "家人",
        notes: String = ""
    ) {
        self.id = id
        self.systemIdentifier = systemIdentifier
        self.name = name
        self.givenName = givenName
        self.familyName = familyName
        self.phoneNumber = phoneNumber
        if let phoneNumbers, !phoneNumbers.isEmpty {
            self.phoneNumbers = phoneNumbers
        } else {
            self.phoneNumbers = [LabeledPhoneNumber(label: "手机", number: phoneNumber)]
        }
        self.email = email
        self.region = region
        self.company = company
        self.avatarInitials = avatarInitials
        self.avatarSymbol = avatarSymbol
        self.avatarImageData = avatarImageData
        self.avatarHue = avatarHue
        self.isFavorite = isFavorite
        self.groupName = groupName
        self.notes = notes
        self.sortKey = Self.computeSortKey(for: name)
        self.resolvedMonogram = Self.computeMonogram(
            name: name,
            givenName: givenName,
            familyName: familyName,
            avatarInitials: avatarInitials
        )
        self.t9SearchKey = Self.computeT9Key(for: name)
    }

    var filterMembershipKey: String {
        systemIdentifier ?? id.uuidString
    }

    var allPhoneNumbers: [LabeledPhoneNumber] {
        phoneNumbers.isEmpty ? [LabeledPhoneNumber(label: "手机", number: phoneNumber)] : phoneNumbers
    }

    /// 严格遵循 iOS 原生通讯录首字规则（初始化时一次性预计算，杜绝列表滚动与返回重绘开销）：
    /// - 中文：取系统通讯录 Last Name（姓氏）栏单字
    /// - 英文：取 First Name 与 Last Name 的首字母大写（如 Sitong Dong -> SD, Jianhua Guo -> JG）
    private static func computeMonogram(
        name: String,
        givenName: String?,
        familyName: String?,
        avatarInitials: String
    ) -> String {
        let fam = (familyName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let giv = (givenName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        if let firstFam = fam.first, isCJK(firstFam) {
            return String(firstFam)
        }
        if let firstGiv = giv.first, let firstFam = fam.first {
            return (String(firstGiv) + String(firstFam)).uppercased()
        }

        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let first = clean.first, isCJK(first) {
            return String(first)
        }
        let words = clean.split(whereSeparator: \.isWhitespace).map(String.init)
        if words.count >= 2, let w1 = words.first?.first, let w2 = words.last?.first {
            return (String(w1) + String(w2)).uppercased()
        }
        if let first = clean.first {
            return String(first).uppercased()
        }
        return avatarInitials
    }

    private static func isCJK(_ ch: Character) -> Bool {
        ch.unicodeScalars.contains { scalar in
            (0x4E00...0x9FFF).contains(scalar.value) || (0x3400...0x4DBF).contains(scalar.value)
        }
    }

    private static func computeSortKey(for name: String) -> String {
        let first = name.trimmingCharacters(in: .whitespacesAndNewlines).first.map { String($0) } ?? "#"
        let mutable = NSMutableString(string: first)
        CFStringTransform(mutable, nil, kCFStringTransformToLatin, false)
        CFStringTransform(mutable, nil, kCFStringTransformStripDiacritics, false)
        let letter = String(mutable).uppercased().first
        if let letter, letter.isASCII && letter.isLetter {
            return String(letter)
        }
        return "#"
    }

    /// 预计算 T9 拨号检索键（中文转无声调拼音 + 英文原字母 -> 标准电话键位 2-9，同时拼接首字母缩写），支持展开态拨号盘毫秒级检索
    private static func computeT9Key(for name: String) -> String {
        let mutable = NSMutableString(string: name.trimmingCharacters(in: .whitespacesAndNewlines))
        CFStringTransform(mutable, nil, kCFStringTransformToLatin, false)
        CFStringTransform(mutable, nil, kCFStringTransformStripDiacritics, false)
        let latin = String(mutable).lowercased()

        func mapChar(_ ch: Character) -> Character? {
            switch ch {
            case "a", "b", "c": return "2"
            case "d", "e", "f": return "3"
            case "g", "h", "i": return "4"
            case "j", "k", "l": return "5"
            case "m", "n", "o": return "6"
            case "p", "q", "r", "s": return "7"
            case "t", "u", "v": return "8"
            case "w", "x", "y", "z": return "9"
            case "0"..."9": return ch
            default: return nil
            }
        }

        let words = latin.split { !$0.isLetter && !$0.isNumber }
        var fullDigits = ""
        var initialDigits = ""
        for word in words {
            if let first = word.first, let d = mapChar(first) {
                initialDigits.append(d)
            }
            for ch in word {
                if let d = mapChar(ch) {
                    fullDigits.append(d)
                }
            }
        }
        return "\(fullDigits) \(initialDigits)"
    }
}

enum AvatarStyle: String, CaseIterable, Hashable {
    case slate
    case blue
    case green
    case indigo
    case orange
    case pink
    case teal
    case red

    var gradientColors: [Color] {
        switch self {
        case .slate:
            return [Color(red: 0.62, green: 0.65, blue: 0.70), Color(red: 0.48, green: 0.51, blue: 0.56)]
        case .blue:
            return [Color(red: 0.34, green: 0.68, blue: 1.0), Color(red: 0.10, green: 0.45, blue: 0.96)]
        case .green:
            return [Color(red: 0.30, green: 0.85, blue: 0.45), Color(red: 0.12, green: 0.68, blue: 0.32)]
        case .indigo:
            return [Color(red: 0.48, green: 0.46, blue: 0.98), Color(red: 0.32, green: 0.28, blue: 0.86)]
        case .orange:
            return [Color(red: 1.0, green: 0.67, blue: 0.25), Color(red: 0.95, green: 0.46, blue: 0.14)]
        case .pink:
            return [Color(red: 1.0, green: 0.42, blue: 0.62), Color(red: 0.88, green: 0.22, blue: 0.44)]
        case .teal:
            return [Color(red: 0.24, green: 0.80, blue: 0.82), Color(red: 0.08, green: 0.58, blue: 0.68)]
        case .red:
            return [Color(red: 1.0, green: 0.42, blue: 0.38), Color(red: 0.86, green: 0.20, blue: 0.20)]
        }
    }
}

// MARK: - Call Record & Recording Transcript

enum CallDirection: String, Hashable {
    case incoming
    case outgoing
    case missed
}

struct TranscriptLine: Identifiable, Hashable {
    let id: UUID
    let speaker: String
    let isRemote: Bool
    let timestamp: String
    let text: String

    init(id: UUID = UUID(), speaker: String, isRemote: Bool, timestamp: String, text: String) {
        self.id = id
        self.speaker = speaker
        self.isRemote = isRemote
        self.timestamp = timestamp
        self.text = text
    }
}

struct CallRecord: Identifiable, Hashable {
    let id: UUID
    var displayName: String
    var phoneNumber: String
    var region: String
    var direction: CallDirection
    var date: Date
    var durationSeconds: Int
    var simLabel: String
    var hasRecording: Bool
    var recordingFileName: String?
    var hasVoicemail: Bool
    var isSpam: Bool
    var aiSummary: String?
    var transcript: [TranscriptLine]
    var avatarInitials: String
    var avatarSymbol: String?
    var avatarHue: AvatarStyle
    var callCount: Int

    init(
        id: UUID = UUID(),
        displayName: String,
        phoneNumber: String,
        region: String,
        direction: CallDirection,
        date: Date,
        durationSeconds: Int,
        simLabel: String = "联通 VoLTE",
        hasRecording: Bool = false,
        recordingFileName: String? = nil,
        hasVoicemail: Bool = false,
        isSpam: Bool = false,
        aiSummary: String? = nil,
        transcript: [TranscriptLine] = [],
        avatarInitials: String,
        avatarSymbol: String? = nil,
        avatarHue: AvatarStyle = .slate,
        callCount: Int = 1
    ) {
        self.id = id
        self.displayName = displayName
        self.phoneNumber = phoneNumber
        self.region = region
        self.direction = direction
        self.date = date
        self.durationSeconds = durationSeconds
        self.simLabel = simLabel
        self.hasRecording = hasRecording
        self.recordingFileName = recordingFileName
        self.hasVoicemail = hasVoicemail
        self.isSpam = isSpam
        self.aiSummary = aiSummary
        self.transcript = transcript
        self.avatarInitials = avatarInitials
        self.avatarSymbol = avatarSymbol
        self.avatarHue = avatarHue
        self.callCount = callCount
    }

    var formattedDuration: String {
        if durationSeconds <= 0 {
            return direction == .missed ? "未接听" : "已取消"
        }
        let mins = durationSeconds / 60
        let secs = durationSeconds % 60
        if mins == 0 {
            return "\(secs) 秒"
        }
        return "\(mins) 分 \(secs) 秒"
    }
}

// MARK: - SMS / MMS Conversation Models

struct SMSMessage: Identifiable, Hashable {
    let id: UUID
    var text: String
    var date: Date
    var isFromMe: Bool
    var verificationCode: String?
    var deliveryStatus: String?

    init(
        id: UUID = UUID(),
        text: String,
        date: Date,
        isFromMe: Bool,
        verificationCode: String? = nil,
        deliveryStatus: String? = nil
    ) {
        self.id = id
        self.text = text
        self.date = date
        self.isFromMe = isFromMe
        self.verificationCode = verificationCode ?? SMSCodeExtractor.extract(from: text)
        self.deliveryStatus = deliveryStatus
    }
}

struct SMSConversation: Identifiable, Hashable {
    let id: UUID
    var senderName: String
    var phoneNumber: String
    var avatarInitials: String
    var avatarSymbol: String?
    var avatarHue: AvatarStyle
    var isPinned: Bool
    var isMuted: Bool
    var unreadCount: Int
    var isServiceSender: Bool
    var messages: [SMSMessage]

    init(
        id: UUID = UUID(),
        senderName: String,
        phoneNumber: String,
        avatarInitials: String,
        avatarSymbol: String? = nil,
        avatarHue: AvatarStyle = .slate,
        isPinned: Bool = false,
        isMuted: Bool = false,
        unreadCount: Int = 0,
        isServiceSender: Bool = false,
        messages: [SMSMessage]
    ) {
        self.id = id
        self.senderName = senderName
        self.phoneNumber = phoneNumber
        self.avatarInitials = avatarInitials
        self.avatarSymbol = avatarSymbol
        self.avatarHue = avatarHue
        self.isPinned = isPinned
        self.isMuted = isMuted
        self.unreadCount = unreadCount
        self.isServiceSender = isServiceSender
        self.messages = messages
    }

    var lastMessage: SMSMessage? {
        messages.last
    }

    var latestVerificationCode: String? {
        for msg in messages.reversed() where !msg.isFromMe {
            if let code = msg.verificationCode {
                return code
            }
        }
        return nil
    }
}

// MARK: - Active / Incoming Call Session

struct CallSession: Identifiable, Equatable {
    let id: UUID
    var displayName: String
    var phoneNumber: String
    var region: String
    var avatarInitials: String
    var avatarSymbol: String?
    var avatarHue: AvatarStyle
    var isIncoming: Bool
    var isAnswered: Bool
    var startedAt: Date
    var connectedAt: Date?
    var isMuted: Bool = false
    var isSpeakerOn: Bool = false
    var isRecording: Bool = false
    var recordingStartedAt: Date? = nil
    var recordingFileName: String? = nil
    var showLiveCaptions: Bool = false
    var liveCaptionStatusText: String? = nil
    var showInCallKeypad: Bool = false
    var dtmfEntered: String = ""
    var liveCaptionLines: [TranscriptLine] = []
}

// MARK: - U60 Pro Gateway Status Model

struct U60GatewayStatus {
    var modelName: String = "ZTE U60 Pro (MU5250 · 港版 STD)"
    var firmwareVersion: String = "BD_HK_MU5250V1.0.0B18 (已锁 OTA)"
    var carrierName: String = "中国联通 5G SA"
    var localNumber: String = "+86 186 **** 8820"
    var networkBand: String = "n78 (3500 MHz)"
    var rsrpDbm: Int = -84
    var sinrDb: Int = 22
    var imsRegistered: Bool = true
    var uplinkMode: String = "家中宽带 Wi-Fi (STA)"
    var relayRegion: String = "香港阿里云 (大陆优化 BGP)"
    var relayLatencyMs: Int = 38
    var audioCodec: String = "Opus 8kHz (G.711 DSP 桥接)"
    var batteryPercent: Int = 65
    var chargeLimitEnabled: Bool = true
    var chargeLimitPercent: Double = 65
    var deviceTempCelsius: Double = 34.2
    var telemetryBlockedCount: Int = 1284
    var apnsReady: Bool = true
    var autoRecordCalls: Bool = false
}

// MARK: - Verification Code Extractor & Relative Time Formatter

enum SMSCodeExtractor {
    static func extract(from text: String) -> String? {
        let keywords = ["验证码", "校验码", "动态码", "动态密码", "code", "Code", "OTP", "取件码"]
        guard keywords.contains(where: { text.contains($0) }) else { return nil }
        let pattern = "(?<![0-9])[0-9]{4,8}(?![0-9])"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        if let match = regex.firstMatch(in: text, range: range),
           let swiftRange = Range(match.range, in: text) {
            return String(text[swiftRange])
        }
        return nil
    }
}

enum NativeTimeFormatter {
    static func shortLabel(for date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "zh_Hans_CN")
            formatter.dateFormat = "HH:mm"
            return formatter.string(from: date)
        } else if calendar.isDateInYesterday(date) {
            return "昨天"
        } else if let daysAgo = calendar.dateComponents([.day], from: date, to: Date()).day, daysAgo < 7 {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "zh_Hans_CN")
            formatter.dateFormat = "EEEE"
            return formatter.string(from: date)
        } else {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "zh_Hans_CN")
            formatter.dateFormat = "M/d"
            return formatter.string(from: date)
        }
    }

    static func detailDateTime(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_Hans_CN")
        formatter.dateFormat = "yyyy年M月d日 HH:mm"
        return formatter.string(from: date)
    }

    static func timerString(seconds: Int) -> String {
        let mins = seconds / 60
        let secs = seconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }
}
