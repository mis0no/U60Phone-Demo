import SwiftUI
import Observation
import UIKit

/// 独立隔离拨号输入状态：输入号码时仅刷新顶部号码显示与退格键，绝不重绘 12 颗液态玻璃按键
@MainActor
@Observable
private final class KeypadDialState {
    var dialedNumber: String = ""
}

struct KeypadView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var dialState = KeypadDialState()
    @State private var showingNewContactSheet = false

    var body: some View {
        // 多设备全形态自适应：
        // - iPhone Duo 展开横屏（horizontalSizeClass == .regular && 宽 > 高）：严格 50% / 50% 左实时 T9 检索 + 右拨号盘；
        // - iPhone Duo 展开竖屏（沿着长边拿起，高 >= 宽）/ 折叠态 / 直板机 iPhone 18 Pro：单栏居中拨号键盘！
        GeometryReader { geo in
            let fullW = geo.size.width + geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing
            let fullH = geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom
            let windowBounds: CGRect? = {
                let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
                return (scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first)?.bounds
            }()
            let isLandscapeOrientation = windowBounds.map { $0.width > $0.height } ?? (fullW > fullH)

            if horizontalSizeClass == .regular && isLandscapeOrientation {
                let hingeW = floor(fullW * 0.5)
                let leftPaneW = max(240, hingeW - geo.safeAreaInsets.leading)
                let rightUsableW = max(230, geo.size.width - leftPaneW)

                ZStack {
                    HStack(spacing: 0) {
                        Color(uiColor: .systemBackground)
                            .frame(width: hingeW)
                        Color(uiColor: .secondarySystemBackground)
                            .frame(maxWidth: .infinity)
                    }
                    .ignoresSafeArea()

                    HStack(spacing: 0) {
                        KeypadSearchPreviewPane(
                            dialState: dialState,
                            onRequestAddContact: {
                                showingNewContactSheet = true
                            }
                        )
                        .frame(width: leftPaneW)
                        .frame(maxHeight: .infinity)

                        regularRightKeypadPane(
                            usableW: rightUsableW,
                            fullW: fullW,
                            hingeW: hingeW,
                            fullH: fullH,
                            topSafeInset: geo.safeAreaInsets.top,
                            bottomSafeInset: geo.safeAreaInsets.bottom
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            } else {
                compactKeypadLayout(geo: geo, fullW: fullW, fullH: fullH)
            }
        }
        .onAppear {
            DTMFTonePlayer.warmUp()
        }
        .sheet(isPresented: $showingNewContactSheet) {
            SystemNewContactSheet(prefillPhone: dialState.dialedNumber) { created in
                showingNewContactSheet = false
                if let created {
                    store.addContact(created)
                    Task {
                        await store.syncSystemContacts()
                    }
                }
            }
            .ignoresSafeArea()
        }
    }

    /// iPhone Duo 展开横屏右 50% 拨号盘面板（点对点复刻 Apple 1024×720 官方截图实测坐标）：
    /// - 键径 10.14%H (68pt)、列距 41.3% (28pt)、行距 21.9% (15pt)
    /// - 水平中轴精确落于物理屏 72.75%W（Col 1 左 59.1%W、Col 3 右 86.4%W，优雅避开右侧竖直 Tab Bar）
    /// - 号码中心 20.0%H、Row 1 顶 28.9%H、Row 5 绿键底 88.7%H（物理底边距 11.25%H = 75pt）
    private func regularRightKeypadPane(
        usableW: CGFloat,
        fullW: CGFloat,
        hingeW: CGFloat,
        fullH: CGFloat,
        topSafeInset: CGFloat,
        bottomSafeInset: CGFloat
    ) -> some View {
        let opticalSpanW = max(230, fullW * 0.455)
        let maxKeyByWidth = floor((opticalSpanW - 32) / 3.826)
        let targetKeyByHeight = (fullH * 0.1014).rounded()
        let keySize = min(74, max(54, min(maxKeyByWidth, targetKeyByHeight)))
        let colSpacing = (keySize * 0.413).rounded()
        let rowSpacing = (keySize * 0.219).rounded()
        let horizontalShiftX = (fullW * 0.7275) - (hingeW + usableW * 0.5)
        let numberDisplayHeight: CGFloat = 54
        let numberTopInGeo = max(48, floor(fullH * 0.200) - numberDisplayHeight * 0.5 - topSafeInset)
        let bottomMarginInGeo = max(16, floor(fullH * 0.1125) - bottomSafeInset)
        let gatewayTopInGeo = max(16, 36 - topSafeInset)

        return VStack(spacing: 0) {
            KeypadSplitNumberDisplay(dialState: dialState)
                .frame(height: numberDisplayHeight)
                .padding(.top, numberTopInGeo)

            Spacer(minLength: 10)

            VStack(spacing: rowSpacing) {
                KeypadDigitGrid(
                    buttonSize: keySize,
                    colSpacing: colSpacing,
                    rowSpacing: rowSpacing,
                    onDigit: { digit in
                        DTMFTonePlayer.play(for: digit)
                        dialState.dialedNumber.append(digit)
                    },
                    onLongPressZero: {
                        if dialState.dialedNumber.hasSuffix("0") {
                            dialState.dialedNumber.removeLast()
                        }
                        dialState.dialedNumber.append("+")
                    }
                )

                HStack(spacing: colSpacing) {
                    KeypadAddContactSlot(
                        dialState: dialState,
                        buttonSize: keySize,
                        onAddContact: {
                            showingNewContactSheet = true
                        }
                    )

                    KeypadCallGlassButton(buttonSize: keySize) {
                        triggerCall()
                    }

                    KeypadBackspaceSlot(dialState: dialState, buttonSize: keySize)
                }
            }
            .padding(.bottom, bottomMarginInGeo)
        }
        .offset(x: horizontalShiftX)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .top) {
            GatewayStatusPillButton(
                latencyMs: store.gateway.relayLatencyMs,
                imsRegistered: store.gateway.imsRegistered,
                inToolbar: false
            ) {
                store.showingDeviceSheet = true
            }
            .offset(x: horizontalShiftX)
            .padding(.top, gatewayTopInGeo)
        }
    }

    private func compactKeypadLayout(geo: GeometryProxy, fullW: CGFloat, fullH: CGFloat) -> some View {
        let usableW = geo.size.width
        let usableH = geo.size.height
        let hasSideRail = geo.safeAreaInsets.trailing >= 44
        let isUnfoldedPortrait = (horizontalSizeClass == .regular && !hasSideRail)
        let isFoldedDuo = hasSideRail
        let isCompactHeight = usableH < 680

        if isFoldedDuo {
            // iPhone Duo 折叠态外屏（703×1024px / 466×678pt，严格点对点复刻 Apple 官方折叠态拨号盘截图）：
            // - 键径 9.90%H (67pt)，列距 41.4% (28pt)，行距 23.5% (16pt)
            // - 水平中心精确落于物理屏 45.5%W（避开右侧竖直 Tab Bar），左列起点 17.9%W、右列终点 73.0%W
            // - Row 1 顶 29.8%H，Row 5 绿键底 88.8%H（物理底边距 11.23%H = 76pt）
            // - 延迟胶囊物理顶距 42pt，下缘 74pt，距号码区 (131pt) 留足 57pt 呼吸空间
            let opticalColumnW = floor(fullW * 0.91)
            let maxKeyByWidth = floor((opticalColumnW - 36) / 3.828)
            let keySize = min(72, max(54, min(maxKeyByWidth, floor(fullH * 0.099))))
            let colSpacing = (keySize * 0.414).rounded()
            let rowSpacing = (keySize * 0.235).rounded()
            let horizontalShiftX = (fullW * 0.455 - geo.safeAreaInsets.leading) - (usableW * 0.5)
            let bottomMarginInGeo = max(16, floor(fullH * 0.1123) - geo.safeAreaInsets.bottom)
            let gatewayTopInGeo = max(16, 42 - geo.safeAreaInsets.top)

            return AnyView(
                VStack(spacing: 0) {
                    Spacer(minLength: 72)

                    KeypadNumberHeader(dialState: dialState, isCompact: true)
                        .frame(height: 58)
                        .padding(.bottom, 14)

                    VStack(spacing: rowSpacing) {
                        KeypadDigitGrid(
                            buttonSize: keySize,
                            colSpacing: colSpacing,
                            rowSpacing: rowSpacing,
                            onDigit: { digit in
                                DTMFTonePlayer.play(for: digit)
                                dialState.dialedNumber.append(digit)
                            },
                            onLongPressZero: {
                                if dialState.dialedNumber.hasSuffix("0") {
                                    dialState.dialedNumber.removeLast()
                                }
                                dialState.dialedNumber.append("+")
                            }
                        )

                        HStack(spacing: colSpacing) {
                            KeypadAddContactSlot(
                                dialState: dialState,
                                buttonSize: keySize,
                                onAddContact: {
                                    showingNewContactSheet = true
                                }
                            )

                            KeypadCallGlassButton(buttonSize: keySize) {
                                triggerCall()
                            }

                            KeypadBackspaceSlot(dialState: dialState, buttonSize: keySize)
                        }
                    }
                    .padding(.bottom, bottomMarginInGeo)
                }
                .offset(x: horizontalShiftX)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .top) {
                    GatewayStatusPillButton(
                        latencyMs: store.gateway.relayLatencyMs,
                        imsRegistered: store.gateway.imsRegistered,
                        inToolbar: false
                    ) {
                        store.showingDeviceSheet = true
                    }
                    .offset(x: horizontalShiftX)
                    .padding(.top, gatewayTopInGeo)
                }
                .background(Color(uiColor: .systemBackground).ignoresSafeArea())
            )
        } else if isUnfoldedPortrait {
            // iPhone Duo 展开竖屏（720×1024px / 669×951pt，点对点复刻 Apple 官方展开竖屏拨号截图）：
            // - 水平居中 50.0%W，键径 9.28%H (88pt)，列距 26.8% (24pt)，Row 1..4 行距 21.6% (19pt)，Row 4->5 绿键行距 28.4% (25pt)
            // - Row 1 顶 27.5%H，Row 5 绿键底 82.9%H（物理底边距 17.09%H = 162pt，恰到好处悬停在底栏上方）
            // - 延迟胶囊物理顶距 48pt，与下方号码区保持充裕净距
            let maxKeyByWidth = floor((usableW - 72) / 3.536)
            let keySize = min(92, max(72, min(maxKeyByWidth, (fullH * 0.0928).rounded())))
            let colSpacing = (keySize * 0.268).rounded()
            let rowSpacing = (keySize * 0.216).rounded()
            let callRowExtraGap = (keySize * 0.068).rounded()
            let bottomMarginInGeo = max(20, floor(fullH * 0.1709) - geo.safeAreaInsets.bottom)
            let gatewayTopInGeo = max(18, 48 - geo.safeAreaInsets.top)

            return AnyView(
                VStack(spacing: 0) {
                    Spacer(minLength: 76)

                    KeypadNumberHeader(dialState: dialState, isCompact: false)
                        .frame(height: 74)
                        .padding(.bottom, 14)

                    VStack(spacing: rowSpacing) {
                        KeypadDigitGrid(
                            buttonSize: keySize,
                            colSpacing: colSpacing,
                            rowSpacing: rowSpacing,
                            onDigit: { digit in
                                DTMFTonePlayer.play(for: digit)
                                dialState.dialedNumber.append(digit)
                            },
                            onLongPressZero: {
                                if dialState.dialedNumber.hasSuffix("0") {
                                    dialState.dialedNumber.removeLast()
                                }
                                dialState.dialedNumber.append("+")
                            }
                        )

                        HStack(spacing: colSpacing) {
                            KeypadAddContactSlot(
                                dialState: dialState,
                                buttonSize: keySize,
                                onAddContact: {
                                    showingNewContactSheet = true
                                }
                            )

                            KeypadCallGlassButton(buttonSize: keySize) {
                                triggerCall()
                            }

                            KeypadBackspaceSlot(dialState: dialState, buttonSize: keySize)
                        }
                        .padding(.top, callRowExtraGap)
                    }
                    .padding(.bottom, bottomMarginInGeo)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .top) {
                    GatewayStatusPillButton(
                        latencyMs: store.gateway.relayLatencyMs,
                        imsRegistered: store.gateway.imsRegistered,
                        inToolbar: false
                    ) {
                        store.showingDeviceSheet = true
                    }
                    .padding(.top, gatewayTopInGeo)
                }
                .background(Color(uiColor: .systemBackground).ignoresSafeArea())
            )
        }

        // 直板机 iPhone（如 iPhone 18 Pro 402×874）：保留已精确校准的原拨号盘位置，仅微调顶部延迟胶囊远离灵动岛边缘
        let maxKeyByWidth = floor((usableW - 56) / 3.64)
        let maxKeyByHeight = floor((usableH - 220) / 5.75)
        let keySize = min(78, max(56, min(maxKeyByWidth, maxKeyByHeight)))
        let colSpacing = (keySize * (25.0 / 78.0)).rounded()
        let rowSpacing = (keySize * (17.5 / 78.0)).rounded()
        let headerHeight: CGFloat = isCompactHeight ? 56 : 70
        let bottomLift: CGFloat = min(94, max(20, usableH * 0.125))

        return AnyView(
            VStack(spacing: 0) {
                GatewayStatusPillButton(
                    latencyMs: store.gateway.relayLatencyMs,
                    imsRegistered: store.gateway.imsRegistered,
                    inToolbar: false
                ) {
                    store.showingDeviceSheet = true
                }
                .padding(.top, 16)

                Spacer(minLength: isCompactHeight ? 6 : 8)

                KeypadNumberHeader(dialState: dialState, isCompact: isCompactHeight)
                    .frame(height: headerHeight)
                    .padding(.bottom, isCompactHeight ? 6 : 10)

                VStack(spacing: rowSpacing) {
                    KeypadDigitGrid(
                        buttonSize: keySize,
                        colSpacing: colSpacing,
                        rowSpacing: rowSpacing,
                        onDigit: { digit in
                            // 已按要求取消拨号键盘马达震动，仅保留原生 DTMF 键音与零延迟入屏
                            DTMFTonePlayer.play(for: digit)
                            dialState.dialedNumber.append(digit)
                        },
                        onLongPressZero: {
                            if dialState.dialedNumber.hasSuffix("0") {
                                dialState.dialedNumber.removeLast()
                            }
                            dialState.dialedNumber.append("+")
                        }
                    )

                    HStack(spacing: colSpacing) {
                        KeypadAddContactSlot(
                            dialState: dialState,
                            buttonSize: keySize,
                            onAddContact: {
                                showingNewContactSheet = true
                            }
                        )

                        KeypadCallGlassButton(buttonSize: keySize) {
                            triggerCall()
                        }

                        KeypadBackspaceSlot(dialState: dialState, buttonSize: keySize)
                    }
                }
                .padding(.bottom, bottomLift)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .systemBackground))
        )
    }

    private func triggerCall() {
        if dialState.dialedNumber.isEmpty {
            if let lastOut = store.callRecords.first(where: { $0.direction == .outgoing }) {
                Haptics.light()
                dialState.dialedNumber = lastOut.phoneNumber
            }
            return
        }
        store.startOutgoingCall(number: dialState.dialedNumber)
    }
}

/// 展开态右栏纯号码顶显（与 Apple iPhone Duo 拨号页一致：大字号等宽数字居中，长按复制/粘贴）
private struct KeypadSplitNumberDisplay: View {
    @Environment(AppStore.self) private var store
    let dialState: KeypadDialState

    var body: some View {
        Text(dialState.dialedNumber.isEmpty ? " " : formattedDisplay(dialState.dialedNumber))
            .font(.system(size: 38, weight: .regular))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.45)
            .padding(.horizontal, 20)
            .contextMenu {
                if !dialState.dialedNumber.isEmpty {
                    Button("复制号码") {
                        UIPasteboard.general.string = dialState.dialedNumber
                        store.showToast("已复制号码")
                    }
                }
                if let pasted = UIPasteboard.general.string, !pasted.isEmpty {
                    Button("粘贴号码") {
                        dialState.dialedNumber = pasted.filter { $0.isNumber || $0 == "+" || $0 == "*" || $0 == "#" }
                    }
                }
            }
    }

    private func formattedDisplay(_ raw: String) -> String {
        if raw.count == 11 && raw.hasPrefix("1") && raw.allSatisfy(\.isNumber) {
            return "\(raw.prefix(3)) \(raw.dropFirst(3).prefix(4)) \(raw.suffix(4))"
        }
        return raw
    }
}

/// 展开态左 50% 实时拨号检索预览面板（严格复刻 iPhone Duo 原生「电话号码 + 查看全部」与「姓名 + 查看全部」T9 检索）
private struct KeypadSearchPreviewPane: View {
    @Environment(AppStore.self) private var store
    let dialState: KeypadDialState
    let onRequestAddContact: () -> Void

    @State private var showAllPhoneMatches = false
    @State private var showAllNameMatches = false

    private struct PhoneMatchItem: Identifiable {
        let id: String
        let contact: PhoneContact
        let matchedNumber: String
    }

    private var queryDigits: String {
        dialState.dialedNumber.filter(\.isNumber)
    }

    private var phoneMatches: [PhoneMatchItem] {
        guard !queryDigits.isEmpty else { return [] }
        var results: [PhoneMatchItem] = []
        for contact in store.contacts {
            if let entry = contact.allPhoneNumbers.first(where: {
                $0.number.filter(\.isNumber).contains(queryDigits)
            }) {
                results.append(PhoneMatchItem(id: "\(contact.id.uuidString)-\(entry.number)", contact: contact, matchedNumber: entry.number))
            }
        }
        return results
    }

    private var nameMatches: [PhoneContact] {
        guard !queryDigits.isEmpty else { return [] }
        let phoneMatchedIDs = Set(phoneMatches.map(\.contact.id))
        return store.contacts.filter { contact in
            !phoneMatchedIDs.contains(contact.id) && contact.t9SearchKey.contains(queryDigits)
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 0) {
                if queryDigits.isEmpty {
                    recentQuickDialSection
                } else if phoneMatches.isEmpty && nameMatches.isEmpty {
                    noMatchesEmptySection
                } else {
                    if !phoneMatches.isEmpty {
                        phoneMatchesSection
                    }
                    if !nameMatches.isEmpty {
                        nameMatchesSection
                            .padding(.top, phoneMatches.isEmpty ? 0 : 22)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 28)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .onChange(of: dialState.dialedNumber) { _, _ in
            showAllPhoneMatches = false
            showAllNameMatches = false
        }
    }

    private var phoneMatchesSection: some View {
        let visible = showAllPhoneMatches ? phoneMatches : Array(phoneMatches.prefix(5))
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("电话号码")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.primary)
                Spacer()
                if phoneMatches.count > 5 {
                    Button(showAllPhoneMatches ? "收起" : "查看全部") {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showAllPhoneMatches.toggle()
                        }
                    }
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(.blue)
                }
            }
            .padding(.bottom, 10)

            ForEach(Array(visible.enumerated()), id: \.element.id) { idx, item in
                searchResultRow(
                    contact: item.contact,
                    subtitleAttributed: highlightedPhoneNumber(item.matchedNumber, queryDigits: queryDigits),
                    dialNumber: item.matchedNumber,
                    showDivider: idx < visible.count - 1
                )
            }
        }
    }

    private var nameMatchesSection: some View {
        let visible = showAllNameMatches ? nameMatches : Array(nameMatches.prefix(5))
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("姓名")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.primary)
                Spacer()
                if nameMatches.count > 5 {
                    Button(showAllNameMatches ? "收起" : "查看全部") {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showAllNameMatches.toggle()
                        }
                    }
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(.blue)
                }
            }
            .padding(.bottom, 10)

            ForEach(Array(visible.enumerated()), id: \.element.id) { idx, contact in
                let subtitleText = (contact.company?.isEmpty == false ? contact.company! : contact.phoneNumber)
                searchResultRow(
                    contact: contact,
                    subtitleAttributed: secondaryAttributed(subtitleText),
                    dialNumber: contact.phoneNumber,
                    showDivider: idx < visible.count - 1
                )
            }
        }
    }

    private func secondaryAttributed(_ text: String) -> AttributedString {
        var attr = AttributedString(text)
        attr.foregroundColor = .secondary
        return attr
    }

    private var recentQuickDialSection: some View {
        let recents = Array(store.callRecords.filter { !$0.isSpam }.prefix(8))
        return VStack(alignment: .leading, spacing: 0) {
            Text("最近通话")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.primary)
                .padding(.bottom, 10)

            ForEach(Array(recents.enumerated()), id: \.element.id) { idx, record in
                let matchedContact = store.contact(matching: record.phoneNumber)
                Button {
                    store.startOutgoingCall(
                        name: record.displayName,
                        number: record.phoneNumber,
                        region: record.region
                    )
                } label: {
                    VStack(spacing: 0) {
                        HStack(spacing: 12) {
                            if let matchedContact {
                                ContactAvatarView(contact: matchedContact, size: 42)
                            } else {
                                ContactAvatarView(initials: "", size: 42, isUnknownCaller: true)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(record.displayName)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(record.direction == .missed ? .red : .primary)
                                    .lineLimit(1)
                                Text(record.region.isEmpty ? record.phoneNumber : record.region)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 8)

                            Image(systemName: "phone.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.blue)
                                .frame(width: 36, height: 36)
                                .background(Color(uiColor: .secondarySystemFill), in: Circle())
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())

                        if idx < recents.count - 1 {
                            Rectangle()
                                .fill(Color(uiColor: .separator).opacity(0.6))
                                .frame(height: 0.5)
                                .padding(.leading, 54)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var noMatchesEmptySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("无匹配联系人")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.primary)

            Button {
                onRequestAddContact()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "person.crop.circle.badge.plus")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(.blue)
                        .frame(width: 38, height: 38)
                        .background(Color.blue.opacity(0.14), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("新建联系人")
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                        Text(dialState.dialedNumber)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(14)
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                store.openMessageFlow(phoneNumber: dialState.dialedNumber)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "message.fill")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.blue)
                        .frame(width: 38, height: 38)
                        .background(Color.blue.opacity(0.14), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("发送短信")
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                        Text("通过家中 U60 Pro 联通卡发送至 \(dialState.dialedNumber)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                }
                .padding(14)
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private func searchResultRow(
        contact: PhoneContact,
        subtitleAttributed: AttributedString,
        dialNumber: String,
        showDivider: Bool
    ) -> some View {
        Button {
            store.startOutgoingCall(
                name: contact.name,
                number: dialNumber,
                region: contact.region
            )
        } label: {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    ContactAvatarView(contact: contact, size: 42)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(contact.name)
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(subtitleAttributed)
                            .font(.subheadline)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    Image(systemName: "phone.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.blue)
                        .frame(width: 36, height: 36)
                        .background(Color(uiColor: .secondarySystemFill), in: Circle())
                }
                .padding(.vertical, 10)
                .contentShape(Rectangle())

                if showDivider {
                    Rectangle()
                        .fill(Color(uiColor: .separator).opacity(0.6))
                        .frame(height: 0.5)
                        .padding(.leading, 54)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func highlightedPhoneNumber(_ raw: String, queryDigits: String) -> AttributedString {
        var attr = AttributedString(raw)
        attr.foregroundColor = .secondary
        guard !queryDigits.isEmpty else { return attr }

        var digitIndices: [String.Index] = []
        var stripped = ""
        var idx = raw.startIndex
        while idx < raw.endIndex {
            let ch = raw[idx]
            if ch.isNumber {
                stripped.append(ch)
                digitIndices.append(idx)
            }
            idx = raw.index(after: idx)
        }

        if let matchRange = stripped.range(of: queryDigits) {
            let startOffset = stripped.distance(from: stripped.startIndex, to: matchRange.lowerBound)
            let endOffset = stripped.distance(from: stripped.startIndex, to: matchRange.upperBound)
            if startOffset < endOffset, endOffset <= digitIndices.count {
                for pos in startOffset..<endOffset {
                    let sIdx = digitIndices[pos]
                    let eIdx = raw.index(after: sIdx)
                    if let aStart = AttributedString.Index(sIdx, within: attr),
                       let aEnd = AttributedString.Index(eIdx, within: attr) {
                        attr[aStart..<aEnd].foregroundColor = .primary
                        attr[aStart..<aEnd].font = .subheadline.weight(.bold)
                    }
                }
            }
        }
        return attr
    }
}

private struct KeypadAddContactSlot: View {
    let dialState: KeypadDialState
    var buttonSize: CGFloat = 78
    let onAddContact: () -> Void

    var body: some View {
        Group {
            if !dialState.dialedNumber.isEmpty {
                Button(action: onAddContact) {
                    Image(systemName: "person.crop.circle.badge.plus")
                        .font(.system(size: buttonSize * (26.0 / 78.0), weight: .regular))
                        .foregroundStyle(.primary)
                        .frame(width: buttonSize, height: buttonSize)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("添加到通讯录")
            } else {
                Color.clear
                    .frame(width: buttonSize, height: buttonSize)
            }
        }
    }
}

private struct KeypadNumberHeader: View {
    @Environment(AppStore.self) private var store
    let dialState: KeypadDialState
    var isCompact: Bool = false

    private var matchedContact: PhoneContact? {
        store.contact(matching: dialState.dialedNumber)
    }

    var body: some View {
        VStack(spacing: 4) {
            Text(dialState.dialedNumber.isEmpty ? " " : formattedDisplay(dialState.dialedNumber))
                .font(.system(size: isCompact ? 30 : 36, weight: .regular, design: .default))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.45)
                .padding(.horizontal, 28)
                .contextMenu {
                    if !dialState.dialedNumber.isEmpty {
                        Button("复制号码") {
                            UIPasteboard.general.string = dialState.dialedNumber
                            store.showToast("已复制号码")
                        }
                    }
                    if let pasted = UIPasteboard.general.string, !pasted.isEmpty {
                        Button("粘贴号码") {
                            dialState.dialedNumber = pasted.filter { $0.isNumber || $0 == "+" || $0 == "*" || $0 == "#" }
                        }
                    }
                }

            if let contact = matchedContact {
                Button {
                    store.startOutgoingCall(
                        name: contact.name,
                        number: contact.phoneNumber,
                        region: contact.region
                    )
                } label: {
                    Text(contact.name)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.blue)
                }
                .buttonStyle(.plain)
            } else if !dialState.dialedNumber.isEmpty {
                Button("发送短信给此号码") {
                    store.openMessageFlow(phoneNumber: dialState.dialedNumber)
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.blue)
            } else {
                Color.clear
                    .frame(height: 18)
            }
        }
    }

    private func formattedDisplay(_ raw: String) -> String {
        let digits = raw
        if digits.count == 11 && digits.hasPrefix("1") && digits.allSatisfy(\.isNumber) {
            let p1 = digits.prefix(3)
            let p2 = digits.dropFirst(3).prefix(4)
            let p3 = digits.suffix(4)
            return "\(p1) \(p2) \(p3)"
        }
        return raw
    }
}

private struct KeypadDigitGrid: View {
    var buttonSize: CGFloat = 78
    var colSpacing: CGFloat = 25
    var rowSpacing: CGFloat = 17.5
    let onDigit: (String) -> Void
    let onLongPressZero: () -> Void

    private let keys: [[(digit: String, letters: String)]] = [
        [("1", ""), ("2", "ABC"), ("3", "DEF")],
        [("4", "GHI"), ("5", "JKL"), ("6", "MNO")],
        [("7", "PQRS"), ("8", "TUV"), ("9", "WXYZ")],
        [("*", ""), ("0", "+"), ("#", "")]
    ]

    var body: some View {
        VStack(spacing: rowSpacing) {
            ForEach(keys.indices, id: \.self) { rowIndex in
                HStack(spacing: colSpacing) {
                    ForEach(keys[rowIndex], id: \.digit) { item in
                        KeypadGlassDigitButton(
                            digit: item.digit,
                            letters: item.letters,
                            buttonSize: buttonSize,
                            onTouchDown: { onDigit(item.digit) },
                            onLongPressZero: item.digit == "0" ? onLongPressZero : nil
                        )
                    }
                }
            }
        }
    }
}

/// 液态玻璃按住拖动橡皮筋阻尼映射：越远阻力越大，柔和限制在 ±limit 之内
private func liquidGlassRubberBand(_ value: CGFloat, limit: CGFloat) -> CGFloat {
    let magnitude = abs(value)
    guard magnitude > 0.001 else { return 0 }
    let damped = limit * (1.0 - exp(-magnitude / 55.0))
    return value >= 0 ? damped : -damped
}

/// 1:1 复刻 iOS 原生电话拨号盘（TelephonyUI TPNumberPadButton）触控物理机制：
/// - 直连 UIKit UIView.touchesBegan / touchesMoved 0ms 跟手触发，无马达震动，保留真实 iOS 27 .glassEffect(.regular, in: .circle)；
/// - 支持按住拖动时随手指方向产生液态玻璃微小偏移与椭圆拉伸形变，松手后平滑回弹；
/// - 调顺滑的液态玻璃膨胀-回弹曲线（0.13s/0.78 顺滑膨胀 + 85ms 峰值保持 + 0.36s/0.62 丝滑回弹），
///   同时复用于「拨号键盘页」与「通话中拨号键盘页」。
struct KeypadGlassDigitButton: View {
    @Environment(\.colorScheme) private var colorScheme
    let digit: String
    let letters: String
    var buttonSize: CGFloat = 78
    var forceWhiteForeground: Bool = false
    var useClearGlass: Bool = false
    let onTouchDown: () -> Void
    let onLongPressZero: (() -> Void)?

    @State private var isTouching = false
    @State private var isSwollen = false
    @State private var dragDelta: CGSize = .zero
    @State private var touchDownAt: Date = .distantPast
    @State private var releaseTask: Task<Void, Never>?
    @State private var longPressTask: Task<Void, Never>?

    private var isDarkAppearance: Bool {
        forceWhiteForeground || colorScheme == .dark
    }

    private var dragOffset: CGSize {
        guard isSwollen else { return .zero }
        return CGSize(
            width: liquidGlassRubberBand(dragDelta.width, limit: 6.5),
            height: liquidGlassRubberBand(dragDelta.height, limit: 6.5)
        )
    }

    private var dragScaleX: CGFloat {
        guard isSwollen else { return 1.0 }
        let ax = min(1.0, abs(dragDelta.width) / 90.0)
        let ay = min(1.0, abs(dragDelta.height) / 90.0)
        return 1.10 + ax * 0.055 - ay * 0.032
    }

    private var dragScaleY: CGFloat {
        guard isSwollen else { return 1.0 }
        let ax = min(1.0, abs(dragDelta.width) / 90.0)
        let ay = min(1.0, abs(dragDelta.height) / 90.0)
        return 1.10 + ay * 0.055 - ax * 0.032
    }

    var body: some View {
        ZStack {
            ZStack {
                // 纯粹原生 iOS 27 Liquid Glass（主拨号页用 .regular，通话海报页用高透 .clear），零人工描边与假高光
                Circle()
                    .fill(.clear)
                    .glassEffect(useClearGlass ? .clear : .regular, in: .circle)

                // 仅保留极轻的按压瞬间语义响应，不遮挡真实光学折射
                Circle()
                    .fill(
                        isDarkAppearance
                            ? Color.white.opacity(isSwollen ? 0.14 : 0.0)
                            : Color.black.opacity(isSwollen ? 0.06 : 0.0)
                    )

                VStack(spacing: 0) {
                    if digit == "*" {
                        SixSpokeAsteriskShape()
                            .stroke(forceWhiteForeground ? Color.white : Color.primary, style: StrokeStyle(lineWidth: 2.1, lineCap: .round))
                            .frame(width: buttonSize >= 76 ? 18 : 17, height: buttonSize >= 76 ? 18 : 17)
                    } else {
                        Text(digit)
                            .font(.system(size: digit == "#" ? (buttonSize >= 76 ? 31 : 28) : (buttonSize >= 76 ? 34 : 30), weight: .regular))
                            .foregroundStyle(forceWhiteForeground ? Color.white : Color.primary)
                    }

                    if !letters.isEmpty {
                        Text(letters)
                            .font(.system(size: buttonSize >= 76 ? 10 : 9, weight: .bold))
                            .tracking(buttonSize >= 76 ? 1.6 : 1.4)
                            .foregroundStyle(forceWhiteForeground ? Color.white.opacity(0.76) : Color.secondary)
                    }
                }
            }
            .frame(width: buttonSize, height: buttonSize)
            .scaleEffect(x: dragScaleX, y: dragScaleY)
            .offset(dragOffset)

            // 触摸传感器保持在未变形坐标系内，避免拖拽形变引发坐标抖动
            ZeroLatencyTouchSensor(
                onTouchDown: { triggerTouchDown() },
                onTouchMoved: { delta in
                    if hypot(delta.width, delta.height) > 16 {
                        longPressTask?.cancel()
                    }
                    withAnimation(.interactiveSpring(response: 0.12, dampingFraction: 0.86)) {
                        dragDelta = delta
                    }
                },
                onTouchUp: { _ in triggerTouchUp() }
            )
            .frame(width: buttonSize, height: buttonSize)
        }
        .accessibilityElement()
        .accessibilityLabel(letters.isEmpty ? digit : "\(digit) \(letters)")
        .accessibilityAddTraits(.isButton)
    }

    private func triggerTouchDown() {
        guard !isTouching else { return }
        isTouching = true
        releaseTask?.cancel()
        longPressTask?.cancel()
        touchDownAt = Date()
        dragDelta = .zero

        // 0ms 首帧起跳 + 顺滑饱满的液态玻璃膨胀曲线
        withAnimation(.spring(response: 0.13, dampingFraction: 0.78)) {
            isSwollen = true
        }
        onTouchDown()

        if let onLongPressZero {
            longPressTask = Task {
                try? await Task.sleep(for: .milliseconds(550))
                guard !Task.isCancelled, isTouching else { return }
                onLongPressZero()
            }
        }
    }

    private func triggerTouchUp() {
        isTouching = false
        longPressTask?.cancel()
        releaseTask?.cancel()

        // 85ms 柔顺峰值保持 + 0.36s/0.62 丝滑液态玻璃回弹（形变位移一并平滑归零）
        let elapsedMs = Date().timeIntervalSince(touchDownAt) * 1000
        let remainingMs = max(0, 85 - elapsedMs)

        releaseTask = Task {
            if remainingMs > 2 {
                try? await Task.sleep(for: .milliseconds(Int(remainingMs)))
            }
            guard !Task.isCancelled, !isTouching else { return }
            withAnimation(.spring(response: 0.36, dampingFraction: 0.62)) {
                isSwollen = false
                dragDelta = .zero
            }
        }
    }
}

/// 绿色拨号键同样采用直连 UIKit touchesBegan/touchesMoved 0ms 跟手触发 + 方向拖拽微形变 + 丝滑液态玻璃回弹
private struct KeypadCallGlassButton: View {
    var buttonSize: CGFloat = 78
    let onCall: () -> Void

    @State private var isTouching = false
    @State private var isSwollen = false
    @State private var dragDelta: CGSize = .zero
    @State private var touchDownAt: Date = .distantPast
    @State private var releaseTask: Task<Void, Never>?

    private var dragOffset: CGSize {
        guard isSwollen else { return .zero }
        return CGSize(
            width: liquidGlassRubberBand(dragDelta.width, limit: 6.5),
            height: liquidGlassRubberBand(dragDelta.height, limit: 6.5)
        )
    }

    private var dragScaleX: CGFloat {
        guard isSwollen else { return 1.0 }
        let ax = min(1.0, abs(dragDelta.width) / 90.0)
        let ay = min(1.0, abs(dragDelta.height) / 90.0)
        return 1.10 + ax * 0.055 - ay * 0.032
    }

    private var dragScaleY: CGFloat {
        guard isSwollen else { return 1.0 }
        let ax = min(1.0, abs(dragDelta.width) / 90.0)
        let ay = min(1.0, abs(dragDelta.height) / 90.0)
        return 1.10 + ay * 0.055 - ax * 0.032
    }

    var body: some View {
        ZStack {
            ZStack {
                Circle()
                    .fill(.clear)
                    .glassEffect(.regular.tint(.green), in: .circle)

                Circle()
                    .fill(Color.white.opacity(isSwollen ? 0.18 : 0.0))

                Image(systemName: "phone.fill")
                    .font(.system(size: buttonSize * (31.0 / 78.0), weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: buttonSize, height: buttonSize)
            .scaleEffect(x: dragScaleX, y: dragScaleY)
            .offset(dragOffset)

            ZeroLatencyTouchSensor(
                onTouchDown: {
                    guard !isTouching else { return }
                    isTouching = true
                    releaseTask?.cancel()
                    touchDownAt = Date()
                    dragDelta = .zero
                    withAnimation(.spring(response: 0.13, dampingFraction: 0.78)) {
                        isSwollen = true
                    }
                },
                onTouchMoved: { delta in
                    withAnimation(.interactiveSpring(response: 0.12, dampingFraction: 0.86)) {
                        dragDelta = delta
                    }
                },
                onTouchUp: { inside in
                    isTouching = false
                    if inside {
                        onCall()
                    }
                    let elapsedMs = Date().timeIntervalSince(touchDownAt) * 1000
                    let remainingMs = max(0, 85 - elapsedMs)
                    releaseTask?.cancel()
                    releaseTask = Task {
                        if remainingMs > 2 {
                            try? await Task.sleep(for: .milliseconds(Int(remainingMs)))
                        }
                        guard !Task.isCancelled, !isTouching else { return }
                        withAnimation(.spring(response: 0.36, dampingFraction: 0.62)) {
                            isSwollen = false
                            dragDelta = .zero
                        }
                    }
                }
            )
            .frame(width: buttonSize, height: buttonSize)
        }
        .accessibilityElement()
        .accessibilityLabel("呼叫")
        .accessibilityAddTraits(.isButton)
    }
}

/// 零延迟 UIKit 原生触摸传感器：直接重写 touchesBegan/touchesMoved/touchesEnded，
/// 彻底绕过 SwiftUI DragGesture 的多帧手势识别等待，120Hz 首帧瞬间响应并实时回传拖拽向量！
private struct ZeroLatencyTouchSensor: UIViewRepresentable {
    let onTouchDown: () -> Void
    var onTouchMoved: ((CGSize) -> Void)? = nil
    let onTouchUp: (Bool) -> Void

    func makeUIView(context: Context) -> TouchSensorUIView {
        let view = TouchSensorUIView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = true
        view.onTouchDown = onTouchDown
        view.onTouchMoved = onTouchMoved
        view.onTouchUp = onTouchUp
        return view
    }

    func updateUIView(_ uiView: TouchSensorUIView, context: Context) {
        uiView.onTouchDown = onTouchDown
        uiView.onTouchMoved = onTouchMoved
        uiView.onTouchUp = onTouchUp
    }

    final class TouchSensorUIView: UIView {
        var onTouchDown: (() -> Void)?
        var onTouchMoved: ((CGSize) -> Void)?
        var onTouchUp: ((Bool) -> Void)?
        private var touchOrigin: CGPoint?

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            touchOrigin = touches.first?.location(in: self)
            onTouchDown?()
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let origin = touchOrigin, let current = touches.first?.location(in: self) else { return }
            onTouchMoved?(CGSize(width: current.x - origin.x, height: current.y - origin.y))
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            touchOrigin = nil
            let inside = touches.first.map { bounds.insetBy(dx: -12, dy: -12).contains($0.location(in: self)) } ?? true
            onTouchUp?(inside)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            touchOrigin = nil
            onTouchUp?(false)
        }
    }
}

private struct KeypadBackspaceSlot: View {
    let dialState: KeypadDialState
    var buttonSize: CGFloat = 78

    var body: some View {
        Group {
            if !dialState.dialedNumber.isEmpty {
                Button {
                    dialState.dialedNumber.removeLast()
                } label: {
                    Image(systemName: "delete.left.fill")
                        .font(.system(size: buttonSize * (24.0 / 78.0), weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: buttonSize, height: buttonSize)
                }
                .buttonStyle(.plain)
                .simultaneousGesture(
                    LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                        dialState.dialedNumber = ""
                    }
                )
            } else {
                Color.clear
                    .frame(width: buttonSize, height: buttonSize)
            }
        }
    }
}
