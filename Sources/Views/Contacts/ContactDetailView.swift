import SwiftUI
import UIKit

struct ContactDetailView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    let contactID: UUID?
    let fallbackContact: PhoneContact?

    @State private var showingEditSheet = false
    @State private var flashedPhoneID: UUID?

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
                let usesDarkStatusBar = (colorScheme == .light && contact.avatarImageData == nil)

                ZStack {
                    // 原生 3×3 MeshGradient 日/夜自适应全屏海报，为上层 .glassEffect(.clear) 提供真实光学折射
                    PosterMeshBackgroundView(imageData: contact.avatarImageData)

                    // 整个名片页面作为一个统一滚动视图上下滑动（多号码卡片固定完整高度不内部裁切）
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            heroAvatar(for: contact)
                                .padding(.top, 10)

                            // 联系人姓名（无下方归属地小字）
                            Text(contact.name)
                                .font(.system(size: 28, weight: .bold))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)
                                .padding(.top, 18)
                                .padding(.horizontal, 24)

                            // 4 颗 62×62pt 纯原生高透光 .glassEffect(.clear.interactive(), in: .circle) 按钮（间距 10pt，纯白实心图标）
                            HStack(spacing: 10) {
                                posterActionCircle(symbol: "message.fill") {
                                    _ = store.startOrOpenConversation(recipient: contact.phoneNumber, initialText: "")
                                    store.selectedTab = .messages
                                    store.showToast("已打开与「\(contact.name)」的信息", symbol: "message.fill")
                                }

                                posterActionCircle(symbol: "phone.fill") {
                                    store.startOutgoingCall(
                                        name: contact.name,
                                        number: contact.phoneNumber,
                                        region: contact.region
                                    )
                                }

                                posterActionCircle(symbol: "doc.on.doc.fill") {
                                    let allPhones = contact.allPhoneNumbers.map(\.number).joined(separator: "\n")
                                    UIPasteboard.general.string = allPhones
                                    Haptics.success()
                                    store.showToast("已复制号码 \(contact.phoneNumber)", symbol: "doc.on.doc.fill")
                                }

                                posterActionCircle(
                                    symbol: "star.fill",
                                    iconColor: contact.isFavorite ? Color(red: 1.0, green: 0.84, blue: 0.04) : .white
                                ) {
                                    toggleFavorite(contact)
                                }
                            }
                            .padding(.top, 18)

                            // 仅保留全部电话号码单卡（柔和半透明底、零人工硬描边）
                            phoneNumbersCard(for: contact)
                                .padding(.top, 20)
                                .padding(.horizontal, 16)
                        }
                        .padding(.bottom, 36)
                    }
                    .scrollEdgeEffectStyle(.soft, for: .top)
                }
                .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
                .toolbarColorScheme(usesDarkStatusBar ? .light : .dark, for: .navigationBar)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("编辑") {
                            showingEditSheet = true
                        }
                        .fontWeight(.medium)
                    }
                }
                .sheet(isPresented: $showingEditSheet) {
                    SystemNewContactSheet(
                        prefillName: contact.name,
                        prefillPhone: contact.phoneNumber
                    ) { updated in
                        showingEditSheet = false
                        if let updated {
                            store.addContact(updated)
                        }
                    }
                    .ignoresSafeArea()
                }
            } else {
                ContentUnavailableView("联系人不存在", systemImage: "person.crop.circle.badge.xmark")
            }
        }
    }

    @ViewBuilder
    private func heroAvatar(for contact: PhoneContact) -> some View {
        if let data = contact.avatarImageData, let uiImage = UIImage(data: data) {
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFill()
                .frame(width: 225, height: 225)
                .clipShape(RoundedRectangle(cornerRadius: 50, style: .continuous))
        } else {
            // 纯原生高透光 .glassEffect(.clear, in: .circle) 225pt 圆形液态玻璃，零人工描边与假填充
            ZStack {
                Text(contact.resolvedMonogram)
                    .font(.system(size: 92, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.95))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .padding(.horizontal, 20)
            }
            .frame(width: 225, height: 225)
            .glassEffect(.clear, in: .circle)
        }
    }

    private func posterActionCircle(
        symbol: String,
        iconColor: Color = .white,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 23, weight: .semibold))
                .foregroundStyle(iconColor)
                .frame(width: 62, height: 62)
        }
        .buttonStyle(.plain)
        .glassEffect(.clear.interactive(), in: .circle)
    }

    private func phoneNumbersCard(for contact: PhoneContact) -> some View {
        let items = contact.allPhoneNumbers
        return VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { idx, entry in
                Button {
                    flashedPhoneID = entry.id
                    Task {
                        try? await Task.sleep(for: .milliseconds(120))
                        withAnimation(.easeOut(duration: 0.16)) {
                            if flashedPhoneID == entry.id { flashedPhoneID = nil }
                        }
                    }
                    store.startOutgoingCall(
                        name: contact.name,
                        number: entry.number,
                        region: contact.region
                    )
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(entry.label)
                                .font(.system(size: 14, weight: .regular))
                                .foregroundStyle(.white.opacity(0.86))
                            Text(entry.number)
                                .font(.system(size: 17, weight: .regular))
                                .foregroundStyle(.white)
                        }

                        Spacer(minLength: 8)

                        Image(systemName: "phone.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity, minHeight: 67, alignment: .leading)
                    .background(flashedPhoneID == entry.id ? Color.white.opacity(0.18) : Color.clear)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PosterRowPressStyle())

                if idx < items.count - 1 {
                    Rectangle()
                        .fill(.white.opacity(0.16))
                        .frame(height: 0.5)
                        .padding(.horizontal, 20)
                }
            }
        }
        .background(
            Color.white.opacity(colorScheme == .dark ? 0.10 : 0.15),
            in: RoundedRectangle(cornerRadius: 26, style: .continuous)
        )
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

private struct PosterRowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Color.white.opacity(0.12) : Color.clear)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
