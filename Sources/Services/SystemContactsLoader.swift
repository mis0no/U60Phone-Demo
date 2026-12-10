import Foundation
import Contacts

struct SystemContactsSnapshot {
    let contacts: [PhoneContact]
    let filters: [ContactListFilter]
}

/// 真实 iOS 系统通讯录读取服务（非阻塞后台枚举：读取联系人、多号码、头像照片，以及真实的系统账户 CNContainer 与自定义列表 CNGroup）
final class SystemContactsLoader {
    static let shared = SystemContactsLoader()
    private init() {}

    func authorizationStatus() -> CNAuthorizationStatus {
        CNContactStore.authorizationStatus(for: .contacts)
    }

    func requestAndFetchSystemContacts() async -> SystemContactsSnapshot {
        let status = authorizationStatus()
        if status == .notDetermined {
            let store = CNContactStore()
            let granted = (try? await store.requestAccess(for: .contacts)) ?? false
            guard granted else { return SystemContactsSnapshot(contacts: [], filters: []) }
        } else if status != .authorized && status != .limited {
            return SystemContactsSnapshot(contacts: [], filters: [])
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
            var validIdentifiers = Set<String>()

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
                validIdentifiers.insert(cn.identifier)

                loaded.append(
                    PhoneContact(
                        systemIdentifier: cn.identifier,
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

            let idOnlyKeys: [CNKeyDescriptor] = [CNContactIdentifierKey as CNKeyDescriptor]
            var filters: [ContactListFilter] = []

            // 1. 真实读取系统通讯录账户容器（iCloud / Gmail / Exchange / 我的 iPhone 等）
            let containers = (try? store.containers(matching: nil)) ?? []
            for container in containers {
                let predicate = CNContact.predicateForContactsInContainer(withIdentifier: container.identifier)
                let members = (try? store.unifiedContacts(matching: predicate, keysToFetch: idOnlyKeys)) ?? []
                let memberKeys = Set(members.map(\.identifier)).intersection(validIdentifiers)
                guard !memberKeys.isEmpty else { continue }

                let rawName = container.name.trimmingCharacters(in: .whitespacesAndNewlines)
                let displayName: String
                if rawName.isEmpty {
                    switch container.type {
                    case .local: displayName = "我的 iPhone"
                    case .exchange: displayName = "Exchange"
                    case .cardDAV: displayName = "iCloud"
                    default: displayName = "账户"
                    }
                } else if container.type == .cardDAV && rawName.caseInsensitiveCompare("Card") == .orderedSame {
                    displayName = "iCloud"
                } else {
                    displayName = rawName
                }

                filters.append(
                    ContactListFilter(
                        id: "container:\(container.identifier)",
                        name: displayName,
                        kind: .container,
                        memberKeys: memberKeys,
                        count: memberKeys.count
                    )
                )
            }

            // 2. 真实读取用户在系统「通讯录」App 里创建的全部列表 / 分组（CNGroup）
            let groups = (try? store.groups(matching: nil)) ?? []
            for group in groups {
                let predicate = CNContact.predicateForContactsInGroup(withIdentifier: group.identifier)
                let members = (try? store.unifiedContacts(matching: predicate, keysToFetch: idOnlyKeys)) ?? []
                let memberKeys = Set(members.map(\.identifier)).intersection(validIdentifiers)

                let name = group.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { continue }

                filters.append(
                    ContactListFilter(
                        id: "group:\(group.identifier)",
                        name: name,
                        kind: .group,
                        memberKeys: memberKeys,
                        count: memberKeys.count
                    )
                )
            }

            let sortedContacts = loaded.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
            return SystemContactsSnapshot(contacts: sortedContacts, filters: filters)
        }.value
    }

    /// 真实写入系统通讯录：给指定现有系统联系人追加电话号码（CNSaveRequest.update）
    func appendPhoneNumber(_ number: String, label: String, toSystemIdentifier identifier: String) async -> Bool {
        await Task.detached(priority: .userInitiated) {
            let store = CNContactStore()
            let keys: [CNKeyDescriptor] = [CNContactPhoneNumbersKey as CNKeyDescriptor]
            guard let cn = try? store.unifiedContact(withIdentifier: identifier, keysToFetch: keys),
                  let mutable = cn.mutableCopy() as? CNMutableContact else {
                return false
            }

            let cnLabel: String
            switch label {
            case "家庭", "住宅": cnLabel = CNLabelHome
            case "工作", "公司": cnLabel = CNLabelWork
            default: cnLabel = CNLabelPhoneNumberMobile
            }

            let newEntry = CNLabeledValue(label: cnLabel, value: CNPhoneNumber(stringValue: number))
            mutable.phoneNumbers.append(newEntry)

            let saveRequest = CNSaveRequest()
            saveRequest.update(mutable)
            do {
                try store.execute(saveRequest)
                return true
            } catch {
                return false
            }
        }.value
    }

    /// 真实删除系统通讯录联系人（CNSaveRequest.delete）
    func deleteContact(systemIdentifier identifier: String) async -> Bool {
        await Task.detached(priority: .userInitiated) {
            let store = CNContactStore()
            let keys: [CNKeyDescriptor] = [CNContactIdentifierKey as CNKeyDescriptor]
            guard let cn = try? store.unifiedContact(withIdentifier: identifier, keysToFetch: keys),
                  let mutable = cn.mutableCopy() as? CNMutableContact else {
                return false
            }

            let saveRequest = CNSaveRequest()
            saveRequest.delete(mutable)
            do {
                try store.execute(saveRequest)
                return true
            } catch {
                return false
            }
        }.value
    }

    /// 导出真实 .vcf vCard 临时文件，供系统共享菜单（AirDrop / 微信 / 信息）发送标准名片
    func exportVCardFile(systemIdentifier identifier: String?, fallbackName: String, fallbackPhones: [LabeledPhoneNumber]) -> URL? {
        let store = CNContactStore()
        let cnContact: CNContact
        if let identifier,
           let fetched = try? store.unifiedContact(
               withIdentifier: identifier,
               keysToFetch: [CNContactVCardSerialization.descriptorForRequiredKeys()]
           ) {
            cnContact = fetched
        } else {
            let draft = CNMutableContact()
            draft.givenName = fallbackName
            draft.phoneNumbers = fallbackPhones.map {
                CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: $0.number))
            }
            cnContact = draft
        }

        guard let data = try? CNContactVCardSerialization.data(with: [cnContact]) else { return nil }
        let safeName = fallbackName
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safeName.isEmpty ? "Contact" : safeName).vcf")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}
