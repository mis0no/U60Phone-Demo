import SwiftUI
import UIKit

struct ContactDetailView: View {
    @Environment(AppStore.self) private var store
    let contactID: UUID?
    let fallbackContact: PhoneContact?

    init(contactID: UUID) {
        self.contactID = contactID
        self.fallbackContact = nil
    }

    init(contact: PhoneContact) {
        self.contactID = contact.id
        self.fallbackContact = contact
    }

    private var resolvedContact: PhoneContact? {
        if let id = contactID, let found = store.contacts.first(where: { $0.id == id }) {
            return found
        }
        return fallbackContact
    }

    private var isStoredInContacts: Bool {
        guard let id = contactID else { return false }
        return store.contacts.contains(where: { $0.id == id })
    }

    var body: some View {
        Group {
            if let contact = resolvedContact {
                ScrollView {
                    VStack(spacing: 20) {
                        // 顶部原生渐变海报头
                        VStack(spacing: 12) {
                            ContactAvatarView(
                                initials: contact.avatarInitials,
                                symbol: contact.avatarSymbol,
                                style: contact.avatarHue,
                                size: 104
                            )
                            .shadow(color: .black.opacity(0.14), radius: 14, y: 7)

                            Text(contact.name)
                                .font(.largeTitle.weight(.bold))

                            if let company = contact.company {
                                Text(company)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }

                            // 4 颗 iOS 27 液态玻璃快捷按钮
                            GlassEffectContainer(spacing: 12) {
                                HStack(spacing: 12) {
                                    actionPill(title: "信息", symbol: "message.fill") {
                                        _ = store.startOrOpenConversation(recipient: contact.phoneNumber, initialText: "")
                                        store.selectedTab = .messages
                                        store.showToast("已打开与「\(contact.name)」的短信会话", symbol: "message.fill")
                                    }
                                    actionPill(title: "呼叫", symbol: "phone.fill", tint: .green) {
                                        store.startOutgoingCall(
                                            name: contact.name,
                                            number: contact.phoneNumber,
                                            region: contact.region
                                        )
                                    }
                                    actionPill(title: "复制", symbol: "doc.on.doc.fill") {
                                        UIPasteboard.general.string = contact.phoneNumber
                                        Haptics.success()
                                        store.showToast("已复制号码 \(contact.phoneNumber)")
                                    }
                                    actionPill(
                                        title: contact.isFavorite ? "已收藏" : "收藏",
                                        symbol: contact.isFavorite ? "star.fill" : "star",
                                        tint: contact.isFavorite ? .orange : nil
                                    ) {
                                        toggleFavorite(contact)
                                    }
                                }
                            }
                            .padding(.top, 8)
                        }
                        .padding(.top, 12)

                        // 号码与默认呼出线路卡片
                        VStack(alignment: .leading, spacing: 14) {
                            Button {
                                store.startOutgoingCall(
                                    name: contact.name,
                                    number: contact.phoneNumber,
                                    region: contact.region
                                )
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("手机 · \(contact.region)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(contact.phoneNumber)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.blue)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Divider()

                            HStack {
                                Text("默认主叫线路")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Label("家中联通 VoLTE", systemImage: "simcard.fill")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.green)
                            }

                            if !contact.notes.isEmpty {
                                Divider()
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("备注")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(contact.notes)
                                        .font(.subheadline)
                                        .foregroundStyle(.primary)
                                }
                            }
                        }
                        .padding(16)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .padding(.horizontal, 16)
                    }
                    .padding(.bottom, 32)
                }
                .background(Color(uiColor: .systemGroupedBackground))
                .scrollEdgeEffectStyle(.soft, for: .top)
                .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
                .navigationBarTitleDisplayMode(.inline)
            } else {
                ContentUnavailableView("联系人不存在", systemImage: "person.crop.circle.badge.xmark")
            }
        }
    }

    private func actionPill(title: String, symbol: String, tint: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(tint ?? .blue)
                Text(title)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(tint ?? .blue)
            }
            .frame(width: 76, height: 60)
            .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func toggleFavorite(_ contact: PhoneContact) {
        Haptics.light()
        if let idx = store.contacts.firstIndex(where: { $0.id == contact.id }) {
            store.contacts[idx].isFavorite.toggle()
            store.showToast(
                store.contacts[idx].isFavorite ? "已添加到个人收藏" : "已从个人收藏移除",
                symbol: "star.fill"
            )
        } else if !isStoredInContacts {
            var added = contact
            added.isFavorite = true
            store.contacts.append(added)
            store.showToast("已保存并添加到个人收藏", symbol: "star.fill")
        }
    }
}
