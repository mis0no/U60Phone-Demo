import Foundation
import Security

/// iOS 系统安全存储（Keychain Services）封装：
/// - 登录会话凭据、账号身份隔离存储
/// - 防降级最高可信更新目录版本号持久保存（退出登录不重置！）
final class KeychainStore {
    static let shared = KeychainStore()
    private let service = "com.voxora.client.keychain"

    private init() {}

    @discardableResult
    func saveData(_ data: Data, forKey key: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)

        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(attributes as CFDictionary, nil)
        return status == errSecSuccess
    }

    func loadData(forKey key: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else { return nil }
        return result as? Data
    }

    @discardableResult
    func deleteValue(forKey key: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    func saveCodable<T: Encodable>(_ value: T, forKey key: String) -> Bool {
        guard let data = try? JSONEncoder().encode(value) else { return false }
        return saveData(data, forKey: key)
    }

    func loadCodable<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        guard let data = loadData(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    // MARK: - Anti-Rollback Highest Trusted Update Build (Never cleared on logout)

    private let antiRollbackKey = "voxora.update.highestTrustedBuild"

    func highestTrustedUpdateBuild() -> Int {
        guard let data = loadData(forKey: antiRollbackKey),
              let str = String(data: data, encoding: .utf8),
              let value = Int(str) else {
            let currentBuild = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1") ?? 1
            return currentBuild
        }
        return value
    }

    func recordTrustedUpdateBuild(_ buildNumber: Int) {
        let current = highestTrustedUpdateBuild()
        let next = max(current, buildNumber)
        if let data = String(next).data(using: .utf8) {
            _ = saveData(data, forKey: antiRollbackKey)
        }
    }
}
