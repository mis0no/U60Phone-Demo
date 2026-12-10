import Foundation
import Contacts
import ContactsUI
import SwiftUI

/// iOS 系统通讯录集成（不阻塞主线程读取，未授权时提供清晰授权入口与本地评估联系人）
final class SystemContactsService {
    static let shared = SystemContactsService()
    private init() {}

    func authorizationStatus() -> CNAuthorizationStatus {
        CNContactStore.authorizationStatus(for: .contacts)
    }

    func fetchSystemContactsIfAuthorized() async -> [DirectoryContact] {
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
                CNContactPhoneNumbersKey as CNKeyDescriptor
            ]
            let request = CNContactFetchRequest(keysToFetch: keys)
            var result: [DirectoryContact] = []
            try? store.enumerateContacts(with: request) { cn, _ in
                let phones = cn.phoneNumbers.map { labeled in
                    let label = CNLabeledValue<NSString>.localizedString(forLabel: labeled.label ?? "")
                    return DirectoryContact.LabeledPhone(
                        id: labeled.identifier,
                        label: label.isEmpty ? "手机" : label,
                        number: labeled.value.stringValue
                    )
                }
                guard !phones.isEmpty else { return }
                let formatted = "\(cn.familyName)\(cn.givenName)".trimmingCharacters(in: .whitespacesAndNewlines)
                let fallback = cn.organizationName.isEmpty ? phones[0].number : cn.organizationName
                result.append(
                    DirectoryContact(
                        id: cn.identifier,
                        fullName: formatted.isEmpty ? fallback : formatted,
                        phoneNumbers: phones,
                        organization: cn.organizationName.isEmpty ? nil : cn.organizationName,
                        isFromSystemStore: true
                    )
                )
            }
            return result.sorted { $0.fullName < $1.fullName }
        }.value
    }
}

/// 唤起系统原生新建联系人页面（用于从通话/语音信箱直接添加到 iOS 通讯录）
struct VoxoraSystemNewContactSheet: UIViewControllerRepresentable {
    var prefillPhone: String?
    var prefillName: String?
    var onComplete: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onComplete: onComplete)
    }

    func makeUIViewController(context: Context) -> UINavigationController {
        let contact = CNMutableContact()
        if let prefillName, !prefillName.isEmpty {
            contact.givenName = prefillName
        }
        if let prefillPhone, !prefillPhone.isEmpty {
            contact.phoneNumbers = [
                CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: prefillPhone))
            ]
        }
        let vc = CNContactViewController(forNewContact: contact)
        vc.delegate = context.coordinator
        return UINavigationController(rootViewController: vc)
    }

    func updateUIViewController(_ uiViewController: UINavigationController, context: Context) {}

    final class Coordinator: NSObject, CNContactViewControllerDelegate {
        let onComplete: () -> Void
        init(onComplete: @escaping () -> Void) { self.onComplete = onComplete }

        func contactViewController(_ viewController: CNContactViewController, didCompleteWith contact: CNContact?) {
            onComplete()
        }
    }
}
