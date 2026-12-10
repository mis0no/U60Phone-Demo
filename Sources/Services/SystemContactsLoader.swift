import Foundation
import Contacts

/// 真实 iOS 系统通讯录读取服务（非阻塞后台枚举，读取姓名/姓氏/名、多号码、邮箱与真实联系人头像照片）
final class SystemContactsLoader {
    static let shared = SystemContactsLoader()
    private init() {}

    func authorizationStatus() -> CNAuthorizationStatus {
        CNContactStore.authorizationStatus(for: .contacts)
    }

    func requestAndFetchSystemContacts() async -> [PhoneContact] {
        let status = authorizationStatus()
        if status == .notDetermined {
            let store = CNContactStore()
            let granted = (try? await store.requestAccess(for: .contacts)) ?? false
            guard granted else { return [] }
        } else if status != .authorized && status != .limited {
            return []
        }

        return await Task.detached(priority: .userInitiated) {
            let store = CNContactStore()
            let keys: [CNKeyDescriptor] = [
                CNContactIdentifierKey as CNKeyDescriptor,
                CNContactGivenNameKey as CNKeyDescriptor,
                CNContactFamilyNameKey as CNKeyDescriptor,
                CNContactOrganizationNameKey as CNKeyDescriptor,
                CNContactPhoneNumbersKey as CNKeyDescriptor,
                CNContactEmailAddressesKey as CNKeyDescriptor,
                CNContactImageDataAvailableKey as CNKeyDescriptor,
                CNContactThumbnailImageDataKey as CNKeyDescriptor,
                CNContactImageDataKey as CNKeyDescriptor,
                CNContactFormatter.descriptorForRequiredKeys(for: .fullName)
            ]

            let request = CNContactFetchRequest(keysToFetch: keys)
            var loaded: [PhoneContact] = []

            try? store.enumerateContacts(with: request) { cn, _ in
                let phones: [LabeledPhoneNumber] = cn.phoneNumbers.map { labeled in
                    let localizedLabel = CNLabeledValue<NSString>.localizedString(forLabel: labeled.label ?? "")
                    return LabeledPhoneNumber(
                        label: localizedLabel.isEmpty ? "手机" : localizedLabel,
                        number: labeled.value.stringValue
                    )
                }
                guard let primary = phones.first else { return }

                let formattedName = CNContactFormatter.string(from: cn, style: .fullName)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let fallbackOrg = cn.organizationName.trimmingCharacters(in: .whitespacesAndNewlines)
                let finalName = !formattedName.isEmpty ? formattedName : (!fallbackOrg.isEmpty ? fallbackOrg : primary.number)

                let email = (cn.emailAddresses.first?.value as String?)
                let photoData: Data? = cn.imageDataAvailable ? (cn.imageData ?? cn.thumbnailImageData) : nil

                loaded.append(
                    PhoneContact(
                        name: finalName,
                        givenName: cn.givenName.isEmpty ? nil : cn.givenName,
                        familyName: cn.familyName.isEmpty ? nil : cn.familyName,
                        phoneNumber: primary.number,
                        phoneNumbers: phones,
                        email: email,
                        region: "",
                        company: fallbackOrg.isEmpty ? nil : fallbackOrg,
                        avatarInitials: String(finalName.prefix(1)),
                        avatarSymbol: nil,
                        avatarImageData: photoData,
                        avatarHue: .slate,
                        isFavorite: false,
                        groupName: "iCloud",
                        notes: ""
                    )
                )
            }

            return loaded.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        }.value
    }
}
