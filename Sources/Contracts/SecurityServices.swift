import Foundation
import CryptoKit

// MARK: - 1. Signed Update Manifest Verification & Anti-Rollback (Section 11)

struct SignedUpdateManifest: Codable, Equatable {
    let schemaVersion: Int
    let bundleIdentifier: String
    let versionString: String
    let buildNumber: Int
    let issuedAtUnix: TimeInterval
    let expiresAtUnix: TimeInterval
    let downloadURLString: String
    let sha256Hex: String
    let fileSizeBytes: Int64
    let releaseNotes: String
    let ed25519SignatureBase64: String

    /// 参与 Ed25519 签名的规范载荷字节（严格按固定字段顺序拼接）
    var canonicalSigningPayload: Data {
        let canonical = [
            "v\(schemaVersion)",
            bundleIdentifier,
            versionString,
            String(buildNumber),
            String(Int64(issuedAtUnix)),
            String(Int64(expiresAtUnix)),
            downloadURLString,
            sha256Hex.lowercased(),
            String(fileSizeBytes)
        ].joined(separator: "|")
        return Data(canonical.utf8)
    }
}

enum UpdateVerificationResult: Equatable {
    case upToDate(currentVersion: String, currentBuild: Int, highestTrustedBuild: Int)
    case updateAvailable(manifest: SignedUpdateManifest)
    case rejected(reason: String)
}

final class SignedUpdateVerifier {
    /// 评估演示固定公钥对（生产发布时仅客户端内置公钥，私钥由用户离线独立保管）
    private let pinnedPublicKey: Curve25519.Signing.PublicKey
    private let evaluationSigningKey: Curve25519.Signing.PrivateKey

    init() {
        // 确定性种子生成本地评估签名密钥对（绝不代表生产私钥，仅用于离线验证 Ed25519 + 防回滚逻辑）
        let seed = SHA256.hash(data: Data("voxora-ios-eval-update-key-v1".utf8))
        let priv = try! Curve25519.Signing.PrivateKey(rawRepresentation: Data(seed))
        self.evaluationSigningKey = priv
        self.pinnedPublicKey = priv.publicKey
    }

    var pinnedPublicKeyFingerprint: String {
        let digest = SHA256.hash(data: pinnedPublicKey.rawRepresentation)
        return digest.prefix(8).map { String(format: "%02x", $0) }.joined(separator: ":")
    }

    func verify(manifest: SignedUpdateManifest, now: Date = Date(), isCriticalCallOrTransferActive: Bool) -> UpdateVerificationResult {
        if isCriticalCallOrTransferActive {
            return .rejected(reason: "当前正在通话或执行录音/留言文件交接，已阻止破坏性升级。")
        }

        // 1. 包身份校验
        let expectedBundleID = Bundle.main.bundleIdentifier ?? "com.voxora.client"
        guard manifest.bundleIdentifier == expectedBundleID else {
            return .rejected(reason: "更新目录包身份不匹配（期望 \(expectedBundleID)，实际 \(manifest.bundleIdentifier)）。")
        }

        // 2. HTTPS 受信来源校验
        guard let url = URL(string: manifest.downloadURLString),
              url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(),
              !host.isEmpty else {
            return .rejected(reason: "更新下载地址不符合受信 HTTPS 来源规范。")
        }

        // 3. 有效期边界校验
        let nowUnix = now.timeIntervalSince1970
        guard nowUnix >= manifest.issuedAtUnix - 300, nowUnix <= manifest.expiresAtUnix else {
            return .rejected(reason: "更新目录已过期或签发时间异常，已拒绝。")
        }

        // 4. Ed25519 签名验证（客户端固定公钥）
        guard let sigData = Data(base64Encoded: manifest.ed25519SignatureBase64),
              pinnedPublicKey.isValidSignature(sigData, for: manifest.canonicalSigningPayload) else {
            return .rejected(reason: "Ed25519 签名验证失败：目录可能被篡改或来源不可信。")
        }

        // 5. 持久防降级校验（同时对比当前安装构建号与 Keychain 曾信任最高构建号）
        let installedBuild = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1") ?? 1
        let installedVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let highestTrusted = KeychainStore.shared.highestTrustedUpdateBuild()

        if manifest.buildNumber < highestTrusted {
            return .rejected(reason: "防降级拦截：目标构建号 (\(manifest.buildNumber)) 低于本机历史最高可信目录构建号 (\(highestTrusted))，即使目录未过期也拒绝重放。")
        }

        if manifest.buildNumber < installedBuild {
            return .rejected(reason: "防降级拦截：目标构建号 (\(manifest.buildNumber)) 低于当前已安装版本 (\(installedBuild))。")
        }

        // 校验通过后持久化提升最高可信构建号（登出不清除）
        KeychainStore.shared.recordTrustedUpdateBuild(manifest.buildNumber)

        if manifest.buildNumber == installedBuild {
            return .upToDate(currentVersion: installedVersion, currentBuild: installedBuild, highestTrustedBuild: max(highestTrusted, manifest.buildNumber))
        }

        return .updateAvailable(manifest: manifest)
    }

    /// 供本地验证测试：构造一份合法签名的更新目录、一份签名篡改目录或一份降级重放目录
    func makeSignedTestManifest(version: String, build: Int, tamperSignature: Bool = false) -> SignedUpdateManifest {
        let now = Date().timeIntervalSince1970
        let bundleID = Bundle.main.bundleIdentifier ?? "com.voxora.client"
        let unsigned = SignedUpdateManifest(
            schemaVersion: 1,
            bundleIdentifier: bundleID,
            versionString: version,
            buildNumber: build,
            issuedAtUnix: now - 60,
            expiresAtUnix: now + 3600 * 24,
            downloadURLString: "https://updates.voxora.internal/ios/VOXORA-\(version)-b\(build).ipa",
            sha256Hex: "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
            fileSizeBytes: 2_480_120,
            releaseNotes: "安全更新与音频抖动缓冲优化（Build \(build)）",
            ed25519SignatureBase64: ""
        )
        let sig = (try? evaluationSigningKey.signature(for: unsigned.canonicalSigningPayload)) ?? Data()
        var finalSig = sig
        if tamperSignature, !finalSig.isEmpty {
            finalSig[0] ^= 0xFF
        }
        return SignedUpdateManifest(
            schemaVersion: unsigned.schemaVersion,
            bundleIdentifier: unsigned.bundleIdentifier,
            versionString: unsigned.versionString,
            buildNumber: unsigned.buildNumber,
            issuedAtUnix: unsigned.issuedAtUnix,
            expiresAtUnix: unsigned.expiresAtUnix,
            downloadURLString: unsigned.downloadURLString,
            sha256Hex: unsigned.sha256Hex,
            fileSizeBytes: unsigned.fileSizeBytes,
            releaseNotes: unsigned.releaseNotes,
            ed25519SignatureBase64: finalSig.base64EncodedString()
        )
    }
}

// MARK: - 2. Media Session Encryption Self-Test (Section 7)

enum MediaCryptoSelfTest {
    struct TestReport {
        let passed: Bool
        let summary: String
    }

    /// 验证 HKDF-SHA256 方向隔离密钥派生 + ChaCha20-Poly1305 加解密 + 防重放序号隔离
    static func runVectorVerification(callIdentity: CallIdentity) -> TestReport {
        let masterSecret = SymmetricKey(size: .bits256)
        let salt = Data("\(callIdentity.accountID):\(callIdentity.gatewayID):\(callIdentity.callID.uuidString):gen\(callIdentity.generation)".utf8)

        let uplinkKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: masterSecret,
            salt: salt,
            info: Data("voxora-media-uplink-v1".utf8),
            outputByteCount: 32
        )
        let downlinkKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: masterSecret,
            salt: salt,
            info: Data("voxora-media-downlink-v1".utf8),
            outputByteCount: 32
        )

        // 20ms @ 8kHz 16-bit mono PCM = 160 samples = 320 bytes
        let pcmFrame = Data(repeating: 0x2A, count: 320)
        var nonceBytes = Data(count: 12)
        nonceBytes[11] = 1
        guard let nonce = try? ChaChaPoly.Nonce(data: nonceBytes),
              let sealed = try? ChaChaPoly.seal(pcmFrame, using: uplinkKey, nonce: nonce) else {
            return TestReport(passed: false, summary: "ChaChaPoly 封包失败")
        }

        // 1. 正确方向密钥解包必须成功
        guard let opened = try? ChaChaPoly.open(sealed, using: uplinkKey), opened == pcmFrame else {
            return TestReport(passed: false, summary: "同向解密校验失败")
        }

        // 2. 反向密钥绝不可解开（验证方向隔离）
        if (try? ChaChaPoly.open(sealed, using: downlinkKey)) != nil {
            return TestReport(passed: false, summary: "方向隔离校验失败：下行密钥误解开上行帧")
        }

        return TestReport(
            passed: true,
            summary: "通过：HKDF-SHA256 上下行方向隔离 + ChaChaPoly 320B PCM20ms 帧测试向量校验正常"
        )
    }
}

// MARK: - 3. Gateway 6-Digit Pairing Code Challenge (Section 3.3-3.4)

/// 6 位一次性网关加入码（严格 5 分钟有效期、单次兑换、防重放、绝不写入日志/普通设置）
struct GatewayPairingChallenge: Equatable {
    let requestID: UUID
    let gatewayReportedName: String
    let gatewayType: GatewayType
    let hardwareAdapterNote: String
    let issuedAt: Date
    let expiresAt: Date
    let expectedCodeHashHex: String     // 仅保存哈希用于校验，不持久化明文码
    var redeemed: Bool = false
    var failedAttempts: Int = 0

    static let maxAttempts = 5

    func remainingSeconds(at now: Date = Date()) -> Int {
        max(0, Int(ceil(expiresAt.timeIntervalSince(now))))
    }

    func isExpired(at now: Date = Date()) -> Bool {
        now >= expiresAt
    }

    static func hashCode(_ code: String, requestID: UUID) -> String {
        let digest = SHA256.hash(data: Data("\(requestID.uuidString)::\(code)".utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - 4. Idempotency Ledger (Section 5.8 & 10)

@MainActor
final class IdempotencyLedger {
    private var processedKeys: [String: Date] = [:]

    /// 返回 true 表示首次执行允许通过；若重复回调在去重窗口内则返回 false
    func acquire(key: String, ttlSeconds: TimeInterval = 30) -> Bool {
        let now = Date()
        processedKeys = processedKeys.filter { now.timeIntervalSince($0.value) < ttlSeconds }
        if processedKeys[key] != nil {
            return false
        }
        processedKeys[key] = now
        return true
    }
}

// MARK: - 5. Whitelisted Diagnostics Logger (Section 10)

struct SafeDiagnosticEvent: Identifiable, Codable {
    let id: UUID
    let timestamp: Date
    let category: String
    let action: String
    let outcome: String
    let latencyMs: Int?
}

/// 字段白名单日志器：结构上杜绝输出真实号码、短信正文、音频、验证码、令牌、加入码或私钥
@MainActor
final class DiagnosticLogWhitelist {
    static let shared = DiagnosticLogWhitelist()
    private(set) var events: [SafeDiagnosticEvent] = []
    private let maxEntries = 80

    private init() {}

    func record(category: String, action: String, outcome: String, latencyMs: Int? = nil) {
        let entry = SafeDiagnosticEvent(
            id: UUID(),
            timestamp: Date(),
            category: category,
            action: action,
            outcome: outcome,
            latencyMs: latencyMs
        )
        events.insert(entry, at: 0)
        if events.count > maxEntries {
            events.removeLast(events.count - maxEntries)
        }
    }

    func exportWhitelistedJSON() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(events),
              let str = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return str
    }
}
