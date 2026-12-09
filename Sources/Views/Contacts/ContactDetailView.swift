import SwiftUI
import UIKit

struct ContactDetailView: View {
    @Environment(AppStore.self) private var store
    let contactID: UUID?
    let fallbackContact: PhoneContact?

    @State private var showingEditSheet = false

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
                let posterColors = PosterPaletteExtractor.gradientColors(for: contact.avatarImageData)

                ZStack {
                    // 全屏沉浸式海报渐变（直通状态栏与灵动岛后方；有头像自动取色，无头像使用 Sitong Dong 默认深紫灰渐变）
                    LinearGradient(
                        colors: posterColors,
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .ignoresSafeArea()

                    // 整个名片页面作为一个统一滚动视图上下滑动（多号码卡片固定完整高度不内部裁切）
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            // 顶部居中大头像（默认完整展示不裁切，上滑时随页面平滑进入顶部渐隐区）
                            heroAvatar(for: contact)
                                .padding(.top, 10)

                            // 联系人姓名（无下方归属地小字）
                            Text(contact.name)
                                .font(.system(size: 28, weight: .bold))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)
                                .padding(.top, 18)
                                .padding(.horizontal, 24)

                            // 4 颗实测 60x60pt 圆形液态玻璃按钮（间距 10pt，无底部文字，内部 100% 纯白实心图标）
                            GlassEffectContainer(spacing: 10) {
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

                                    // 收藏按钮默认 100% 纯白实心，点击收藏后高亮系统黄提供明确反馈
                                    posterActionCircle(
                                        symbol: "star.fill",
                                        iconColor: contact.isFavorite ? Color(red: 1.0, green: 0.84, blue: 0.04) : .white
                                    ) {
                                        toggleFavorite(contact)
                                    }
                                }
                            }
                            .padding(.top, 18)

                            // 仅保留全部电话号码单卡（严格按 Apple 截图像素实测：外边距 16pt / 圆角 26pt / 单行 67pt / 左右内边距与分隔线内缩 20pt）
                            phoneNumbersCard(for: contact)
                                .padding(.top, 20)
                                .padding(.horizontal, 16)
                        }
                        .padding(.bottom, 36)
                    }
                    .scrollEdgeEffectStyle(.soft, for: .top)
                }
                .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
                .toolbarColorScheme(.dark, for: .navigationBar)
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
            // 有头像（Apple / 阿里云 / 真实通讯录照片）：完整居中 214pt 圆角矩形海报头像 + 玻璃高光描边
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFill()
                .frame(width: 214, height: 214)
                .clipShape(RoundedRectangle(cornerRadius: 48, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 48, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [.white.opacity(0.42), .white.opacity(0.14), .white.opacity(0.32)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1.2
                        )
                )
                .shadow(color: .black.opacity(0.22), radius: 22, y: 10)
        } else {
            // 无头像（Sitong Dong 默认样式）：214pt 透明液态玻璃首字母圆盘 + 上下高光镜面描边
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [.white.opacity(0.15), .white.opacity(0.04)],
                            center: UnitPoint(x: 0.5, y: 0.32),
                            startRadius: 10,
                            endRadius: 120
                        )
                    )
                    .overlay(
                        Circle()
                            .stroke(
                                LinearGradient(
                                    colors: [.white.opacity(0.75), .white.opacity(0.12), .white.opacity(0.62)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1.6
                            )
                    )
                    .shadow(color: .black.opacity(0.18), radius: 20, y: 10)

                Text(contact.avatarInitials.isEmpty ? String(contact.name.prefix(1)) : contact.avatarInitials)
                    .font(.system(size: 86, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.92))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .padding(.horizontal, 18)
            }
            .frame(width: 214, height: 214)
        }
    }

    private func posterActionCircle(
        symbol: String,
        iconColor: Color = .white,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(iconColor)
                .frame(width: 60, height: 60)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
    }

    private func phoneNumbersCard(for contact: PhoneContact) -> some View {
        let items = contact.allPhoneNumbers
        return VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { idx, entry in
                Button {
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
                    .contentShape(Rectangle())
                }
                .buttonStyle(PosterRowPressStyle())

                if idx < items.count - 1 {
                    Rectangle()
                        .fill(.white.opacity(0.18))
                        .frame(height: 0.5)
                        .padding(.horizontal, 20)
                }
            }
        }
        .background(.white.opacity(0.13), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(.white.opacity(0.16), lineWidth: 0.5)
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
