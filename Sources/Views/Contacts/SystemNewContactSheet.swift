import SwiftUI
import Contacts
import ContactsUI

/// 直接唤起 iOS 原生「新建联系人」界面，保存后直接写入系统通讯录
struct SystemNewContactSheet: UIViewControllerRepresentable {
    var onComplete: (PhoneContact?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onComplete: onComplete)
    }

    func makeUIViewController(context: Context) -> UINavigationController {
        let controller = CNContactViewController(forNewContact: nil)
        controller.contactStore = CNContactStore()
        controller.delegate = context.coordinator
        let nav = UINavigationController(rootViewController: controller)
        return nav
    }

    func updateUIViewController(_ uiViewController: UINavigationController, context: Context) {}

    final class Coordinator: NSObject, CNContactViewControllerDelegate {
        let onComplete: (PhoneContact?) -> Void

        init(onComplete: @escaping (PhoneContact?) -> Void) {
            self.onComplete = onComplete
        }

        func contactViewController(_ viewController: CNContactViewController, didCompleteWith contact: CNContact?) {
            guard let contact else {
                onComplete(nil)
                return
            }

            let fullName = CNContactFormatter.string(from: contact, style: .fullName)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let displayName: String
            if let fullName, !fullName.isEmpty {
                displayName = fullName
            } else if !contact.organizationName.isEmpty {
                displayName = contact.organizationName
            } else {
                displayName = contact.phoneNumbers.first?.value.stringValue ?? "新联系人"
            }

            let phone = contact.phoneNumbers.first?.value.stringValue ?? "未填写号码"
            let initials = String(displayName.prefix(1))

            let created = PhoneContact(
                name: displayName,
                phoneNumber: phone,
                region: "系统通讯录",
                company: contact.organizationName.isEmpty ? nil : contact.organizationName,
                avatarInitials: initials,
                avatarHue: .blue,
                isFavorite: false,
                groupName: "iCloud",
                notes: "已写入 iPhone 系统通讯录"
            )
            onComplete(created)
        }
    }
}
