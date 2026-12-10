import SwiftUI
import Contacts
import ContactsUI

/// 直接唤起 iOS 原生「新建联系人」界面，支持预填号码/姓名，保存后直接写入系统通讯录
struct SystemNewContactSheet: UIViewControllerRepresentable {
    var prefillName: String? = nil
    var prefillPhone: String? = nil
    var onComplete: (PhoneContact?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onComplete: onComplete)
    }

    func makeUIViewController(context: Context) -> UINavigationController {
        let controller: CNContactViewController
        if (prefillName != nil && !(prefillName ?? "").isEmpty) || (prefillPhone != nil && !(prefillPhone ?? "").isEmpty) {
            let draft = CNMutableContact()
            if let prefillName, !prefillName.isEmpty {
                draft.givenName = prefillName
            }
            if let prefillPhone, !prefillPhone.isEmpty {
                draft.phoneNumbers = [
                    CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: prefillPhone))
                ]
            }
            controller = CNContactViewController(forNewContact: draft)
        } else {
            controller = CNContactViewController(forNewContact: nil)
        }
        controller.contactStore = CNContactStore()
        controller.delegate = context.coordinator
        return UINavigationController(rootViewController: controller)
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

            let labeledNumbers: [LabeledPhoneNumber] = contact.phoneNumbers.map { item in
                let rawLabel = item.label.map { CNLabeledValue<NSString>.localizedString(forLabel: $0) } ?? "手机"
                let cleanLabel = rawLabel.isEmpty ? "手机" : rawLabel
                return LabeledPhoneNumber(label: cleanLabel, number: item.value.stringValue)
            }
            let primaryPhone = labeledNumbers.first?.number ?? "未填写号码"
            let email = contact.emailAddresses.first?.value as String?
            let photoData = contact.thumbnailImageData ?? contact.imageData
            let initials = String(displayName.prefix(1))

            let created = PhoneContact(
                systemIdentifier: contact.identifier,
                name: displayName,
                givenName: contact.givenName.isEmpty ? nil : contact.givenName,
                familyName: contact.familyName.isEmpty ? nil : contact.familyName,
                phoneNumber: primaryPhone,
                phoneNumbers: labeledNumbers.isEmpty ? [LabeledPhoneNumber(label: "手机", number: primaryPhone)] : labeledNumbers,
                email: email,
                region: "系统通讯录",
                company: contact.organizationName.isEmpty ? nil : contact.organizationName,
                avatarInitials: initials,
                avatarImageData: photoData,
                avatarHue: .blue,
                isFavorite: false,
                groupName: "iCloud",
                notes: ""
            )
            onComplete(created)
        }
    }
}

/// 直接唤起 iOS 原生「编辑已有联系人」界面（CNContactViewController），修改直接写回系统通讯录
struct SystemEditContactSheet: UIViewControllerRepresentable {
    let systemIdentifier: String
    var onComplete: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onComplete: onComplete)
    }

    func makeUIViewController(context: Context) -> UINavigationController {
        let store = CNContactStore()
        let keys: [CNKeyDescriptor] = [CNContactViewController.descriptorForRequiredKeys()]
        let controller: CNContactViewController
        if let existing = try? store.unifiedContact(withIdentifier: systemIdentifier, keysToFetch: keys) {
            controller = CNContactViewController(for: existing)
            controller.allowsEditing = true
            controller.allowsActions = false
            controller.setEditing(true, animated: false)
        } else {
            controller = CNContactViewController(forNewContact: nil)
        }
        controller.contactStore = store
        controller.delegate = context.coordinator
        return UINavigationController(rootViewController: controller)
    }

    func updateUIViewController(_ uiViewController: UINavigationController, context: Context) {}

    final class Coordinator: NSObject, CNContactViewControllerDelegate {
        let onComplete: () -> Void

        init(onComplete: @escaping () -> Void) {
            self.onComplete = onComplete
        }

        func contactViewController(_ viewController: CNContactViewController, didCompleteWith contact: CNContact?) {
            onComplete()
        }
    }
}

/// 唤起原生系统共享菜单（用于通讯录长按菜单及通话中名片的「共享」，支持真实 .vcf vCard 文件）
struct NativeShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
