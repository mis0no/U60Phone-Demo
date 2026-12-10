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

/// 唤起原生系统联系人选择器（CNContactPickerViewController），用于新建信息右侧「+」添加单人或多人收件人
struct SystemContactPickerSheet: UIViewControllerRepresentable {
    var onSelect: (_ name: String, _ phone: String) -> Void
    var onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onSelect: onSelect, onCancel: onCancel)
    }

    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        picker.displayedPropertyKeys = [CNContactPhoneNumbersKey]
        picker.predicateForEnablingContact = NSPredicate(format: "phoneNumbers.@count > 0")
        // 仅 1 个号码的联系人点选即返回；多号码联系人进入详情由用户点选具体号码（100% 复刻系统信息行为）
        picker.predicateForSelectionOfContact = NSPredicate(format: "phoneNumbers.@count == 1")
        return picker
    }

    func updateUIViewController(_ uiViewController: CNContactPickerViewController, context: Context) {}

    final class Coordinator: NSObject, CNContactPickerDelegate {
        let onSelect: (_ name: String, _ phone: String) -> Void
        let onCancel: () -> Void

        init(onSelect: @escaping (_ name: String, _ phone: String) -> Void, onCancel: @escaping () -> Void) {
            self.onSelect = onSelect
            self.onCancel = onCancel
        }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            guard let phone = contact.phoneNumbers.first?.value.stringValue else {
                onCancel()
                return
            }
            onSelect(Self.displayName(for: contact, fallback: phone), phone)
        }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperty: CNContactProperty) {
            guard let phoneNumber = contactProperty.value as? CNPhoneNumber else {
                onCancel()
                return
            }
            let phone = phoneNumber.stringValue
            onSelect(Self.displayName(for: contactProperty.contact, fallback: phone), phone)
        }

        func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
            onCancel()
        }

        private static func displayName(for contact: CNContact, fallback: String) -> String {
            if let formatted = CNContactFormatter.string(from: contact, style: .fullName)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
               !formatted.isEmpty {
                return formatted
            }
            let org = contact.organizationName.trimmingCharacters(in: .whitespacesAndNewlines)
            return org.isEmpty ? fallback : org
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
