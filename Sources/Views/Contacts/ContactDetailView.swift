import SwiftUI
import UIKit

struct ContactDetailView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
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

                GeometryReader { geo in
                    let totalW = geo.size.width + geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing
                    let totalH = geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom
                    let windowBounds: CGRect? = {
                        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                        let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
                        return (scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first)?.bounds
                    }()
                    let isLandscapeWindow = windowBounds.map { $0.width > $0.height } ?? false
                    let isDuoLandscapeDetail = (horizontalSizeClass == .regular && isLandscapeWindow)
                    let isDuoPortraitDetail = (horizontalSizeClass == .regular && !isLandscapeWindow)
                    // 点对点复刻 Apple iPhone Duo 官方截图：
                    // - 展开横屏右栏 (1024×720)：头像直径 27.9%H (186pt)，头像顶距 17.1%H (114pt)，卡片宽 39.1%W
                    // - 展开竖屏全屏 (720×1024)：头像直径 29.0%H (276pt)，头像顶距 12.0%H (114pt)，卡片宽 70.0%W (468pt)
                    // - 折叠态 & 直板机 iPhone 18 Pro：保持原已校准参数不变
                    let heroSize: CGFloat = isDuoLandscapeDetail
                        ? min(210, max(160, floor(totalH * 0.279)))
                        : (isDuoPortraitDetail
                            ? min(296, max(230, min(totalW * 0.44, floor(totalH * 0.290))))
                            : min(225, max(140, min(geo.size.width * 0.56, totalH * 0.26))))
                    let heroTopPad: CGFloat = isDuoLandscapeDetail
                        ? max(16, floor(totalH * 0.171) - geo.safeAreaInsets.top)
                        : (isDuoPortraitDetail
                            ? max(16, floor(totalH * 0.120) - geo.safeAreaInsets.top)
                            : (geo.safeAreaInsets.top < 30 ? 32 : 10))
                    let actionSize: CGFloat = geo.size.width < 360 ? 56 : 62
                    let cardMaxWidth: CGFloat = isDuoPortraitDetail ? max(400, floor(totalW * 0.70)) : 520
                    let cardHorizontalPadding: CGFloat = isDuoLandscapeDetail ? 12 : 16

                    ZStack {
                        // 原生 3×3 MeshGradient 日/夜自适应全屏海报，为上层 .glassEffect(.clear) 提供真实光学折射
                        PosterMeshBackgroundView(imageData: contact.avatarImageData)

                        // 整个名片页面作为一个统一滚动视图上下滑动（多号码卡片固定完整高度不内部裁切）
                        ScrollView(showsIndicators: false) {
                            VStack(spacing: 0) {
                                heroAvatar(for: contact, size: heroSize)
                                    .padding(.top, heroTopPad)

                                // 联系人姓名（严格匹配原生实测 31pt 粗体，无下方归属地小字）
                                Text(contact.name)
                                    .font(.system(size: heroSize < 190 ? 28 : 32, weight: .bold))
                                    .foregroundStyle(.white)
                                    .multilineTextAlignment(.center)
                                    .padding(.top, heroSize < 190 ? 14 : 18)
                                    .padding(.horizontal, 24)

                                // 4 颗纯原生高透光 .glassEffect(.clear.interactive(), in: .circle) 按钮（纯白实心图标）
                                HStack(spacing: 10) {
                                    posterActionCircle(symbol: "message.fill", size: actionSize) {
                                        store.openMessageFlow(phoneNumber: contact.phoneNumber, displayName: contact.name)
                                    }

                                    posterActionCircle(symbol: "phone.fill", size: actionSize) {
                                        store.startOutgoingCall(
                                            name: contact.name,
                                            number: contact.phoneNumber,
                                            region: contact.region
                                        )
                                    }

                                    posterActionCircle(symbol: "doc.on.doc.fill", size: actionSize) {
                                        let allPhones = contact.allPhoneNumbers.map(\.number).joined(separator: "\n")
                                        UIPasteboard.general.string = allPhones
                                        Haptics.success()
                                        store.showToast("已复制号码 \(contact.phoneNumber)", symbol: "doc.on.doc.fill")
                                    }

                                    posterActionCircle(
                                        symbol: "star.fill",
                                        iconColor: contact.isFavorite ? Color(red: 1.0, green: 0.84, blue: 0.04) : .white,
                                        size: actionSize
                                    ) {
                                        toggleFavorite(contact)
                                    }
                                }
                                .padding(.top, heroSize < 190 ? 14 : 18)

                                // 仅保留全部电话号码单卡（iPhone Duo 展开竖屏严格按 70%W 居中，展开横屏按右栏 39%W 居中）
                                phoneNumbersCard(for: contact)
                                    .frame(maxWidth: cardMaxWidth)
                                    .padding(.top, 20)
                                    .padding(.horizontal, cardHorizontalPadding)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.bottom, 36)
                        }
                        .scrollEdgeEffectStyle(.soft, for: .top)
                    }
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
                    if let sysID = contact.systemIdentifier {
                        SystemEditContactSheet(systemIdentifier: sysID) {
                            showingEditSheet = false
                            Task {
                                await store.syncSystemContacts()
                            }
                        }
                        .ignoresSafeArea()
                    } else {
                        SystemNewContactSheet(
                            prefillName: contact.name,
                            prefillPhone: contact.phoneNumber
                        ) { updated in
                            showingEditSheet = false
                            if let updated {
                                store.addContact(updated)
                                Task {
                                    await store.syncSystemContacts()
                                }
                            }
                        }
                        .ignoresSafeArea()
                    }
                }
            } else {
                ContentUnavailableView("联系人不存在", systemImage: "person.crop.circle.badge.xmark")
            }
        }
    }

    @ViewBuilder
    private func heroAvatar(for contact: PhoneContact, size: CGFloat) -> some View {
        if let data = contact.avatarImageData, let uiImage = PosterPaletteExtractor.cachedImage(for: data) {
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * (50.0 / 225.0), style: .continuous))
        } else {
            // 方案 B：100% 零雾度晶莹透明镜片自适应大头像，圆心 0% 磨砂透出背后海报原色
            CrystalLensAvatarCircle(size: size) {
                Text(contact.resolvedMonogram)
                    .font(.system(size: size * (92.0 / 225.0), weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.95))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .padding(.horizontal, 16)
            }
        }
    }

    private func posterActionCircle(
        symbol: String,
        iconColor: Color = .white,
        size: CGFloat = 62,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * (23.0 / 62.0), weight: .semibold))
                .foregroundStyle(iconColor)
                .frame(width: size, height: size)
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
        store.toggleFavorite(contact)
    }
}

private struct PosterRowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Color.white.opacity(0.12) : Color.clear)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
