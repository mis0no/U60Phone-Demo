import SwiftUI
import UIKit

private struct RecipientChip: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let phone: String
}

/// 原生流式换行布局（iOS 16+ SwiftUI Layout 协议）：
/// 收件人胶囊同行紧排并自动换行；最后一个子视图（输入框）自动占据当前行剩余宽度（剩余 < 56pt 时才自然换行）
private struct RecipientFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6
    var minTrailingFieldWidth: CGFloat = 56

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? 300
        var rowWidth: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalHeight: CGFloat = 0
        let lastIndex = subviews.count - 1

        for (index, subview) in subviews.enumerated() {
            let natural = subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
            let itemWidth = (index == lastIndex) ? min(minTrailingFieldWidth, maxWidth) : min(natural.width, maxWidth)
            let itemHeight = natural.height

            if rowWidth > 0 && rowWidth + horizontalSpacing + itemWidth > maxWidth {
                totalHeight += rowHeight + verticalSpacing
                rowWidth = itemWidth
                rowHeight = itemHeight
            } else {
                if rowWidth > 0 { rowWidth += horizontalSpacing }
                rowWidth += itemWidth
                rowHeight = max(rowHeight, itemHeight)
            }
        }
        totalHeight += rowHeight
        return CGSize(width: maxWidth, height: max(totalHeight, 26))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        let lastIndex = subviews.count - 1

        for (index, subview) in subviews.enumerated() {
            let natural = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            let isTrailingField = (index == lastIndex)
            let minNeeded = isTrailingField ? min(minTrailingFieldWidth, bounds.width) : min(natural.width, bounds.width)

            if x > bounds.minX && x + minNeeded > bounds.maxX {
                x = bounds.minX
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }

            let placedWidth: CGFloat = isTrailingField
                ? max(minNeeded, bounds.maxX - x)
                : min(natural.width, bounds.width)

            subview.place(
                at: CGPoint(x: x, y: y),
                proposal: ProposedViewSize(width: placedWidth, height: natural.height)
            )
            x += placedWidth + horizontalSpacing
            rowHeight = max(rowHeight, natural.height)
        }
    }
}

/// 严格复刻 iOS 27 原生「新信息 / 新建多人信息」Sheet：
/// - 无推荐联系人栏，0ms 瞬开零卡顿；
/// - 顶部原生液态玻璃「收件人：」胶囊 + 己方短信同色绿色多收件人标签 + 右侧「+」唤起系统 CNContactPickerViewController；
/// - 输入姓名/号码关键字时下方实时出现匹配预览（命中段加粗、己方短信绿色），点选即以姓名标签上栏，支持多人群发。
struct NewMessageSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    /// 与己方发送短信气泡严格保持一致的原生绿色
    private let smsGreen = Color(red: 0.18, green: 0.82, blue: 0.35)

    @State private var recipients: [RecipientChip]
    @State private var highlightedChipID: UUID?
    @State private var queryText: String = ""
    @State private var messageText: String = ""
    @State private var showingContactPicker = false
    @State private var expandedContactID: UUID?
    @FocusState private var focusedField: ComposeFocusField?

    enum ComposeFocusField {
        case recipient
        case message
    }

    let onOpenConversation: (UUID) -> Void

    init(
        initialRecipient: String = "",
        initialRecipientName: String? = nil,
        onOpenConversation: @escaping (UUID) -> Void
    ) {
        let trimmed = initialRecipient.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            let displayName = (initialRecipientName?.isEmpty == false) ? (initialRecipientName ?? trimmed) : trimmed
            _recipients = State(initialValue: [RecipientChip(name: displayName, phone: trimmed)])
        } else {
            _recipients = State(initialValue: [])
        }
        self.onOpenConversation = onOpenConversation
    }

    private var trimmedQuery: String {
        queryText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var searchMatches: [PhoneContact] {
        guard !trimmedQuery.isEmpty else { return [] }
        let queryDigits = AppStore.normalizeDigits(trimmedQuery)
        let addedDigits = Set(recipients.map { AppStore.normalizeDigits($0.phone) })

        return store.contacts.filter { contact in
            let matchesName = contact.name.localizedCaseInsensitiveContains(trimmedQuery)
            let matchesPhone = !queryDigits.isEmpty && contact.allPhoneNumbers.contains { entry in
                AppStore.normalizeDigits(entry.number).contains(queryDigits)
            }
            guard matchesName || matchesPhone else { return false }

            // 若该联系人的全部号码都已在收件人栏中，则不重复列出
            let remainingNumbers = contact.allPhoneNumbers.filter {
                !addedDigits.contains(AppStore.normalizeDigits($0.number))
            }
            return !remainingNumbers.isEmpty
        }
    }

    private var canSend: Bool {
        let hasRecipient = !recipients.isEmpty || !trimmedQuery.isEmpty
        let hasBody = !messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return hasRecipient && hasBody
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 1. 原生液态玻璃「收件人：」流式胶囊输入框 + 右侧「+」系统联系人选择
                recipientCapsuleBar
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 8)

                // 2. 实时搜索预览结果 OR 短信渠道提示与空白画布
                if !trimmedQuery.isEmpty {
                    searchPreviewList
                } else {
                    if !recipients.isEmpty {
                        Text("短信 · 中国联通")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .padding(.top, 8)
                    }
                    Spacer()
                }

                // 3. 底部原生液态玻璃输入栏（与对话页一致：左侧「+」圆钮 + 无占位字输入框 + 绿色发送键）
                composerBar
            }
            .navigationTitle(recipients.count >= 2 ? "新建多人信息" : "新信息")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .accessibilityLabel("关闭")
                }
            }
            .sheet(isPresented: $showingContactPicker) {
                SystemContactPickerSheet(
                    onSelect: { name, phone in
                        showingContactPicker = false
                        addRecipient(name: name, phone: phone)
                    },
                    onCancel: {
                        showingContactPicker = false
                    }
                )
                .ignoresSafeArea()
            }
            .onAppear {
                // 无预填收件人时自动聚焦收件人栏；从联系人名片页进入已预填收件人时直接聚焦消息输入栏
                Task { @MainActor in
                    await Task.yield()
                    focusedField = recipients.isEmpty ? .recipient : .message
                }
            }
        }
    }

    private var recipientCapsuleBar: some View {
        HStack(alignment: .center, spacing: 8) {
            Text("收件人：")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            RecipientFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(recipients) { chip in
                    let isSelected = highlightedChipID == chip.id
                    Button {
                        Haptics.light()
                        if isSelected {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                recipients.removeAll { $0.id == chip.id }
                                highlightedChipID = nil
                            }
                        } else {
                            highlightedChipID = chip.id
                        }
                    } label: {
                        Text(chip.name)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(isSelected ? Color.white : smsGreen)
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(
                                isSelected ? smsGreen : Color(uiColor: .tertiarySystemFill),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                }

                TextField("", text: $queryText)
                    .focused($focusedField, equals: .recipient)
                    .font(.subheadline)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .frame(height: 26)
                    .onChange(of: queryText) { _, newValue in
                        if !newValue.isEmpty {
                            highlightedChipID = nil
                        }
                    }
                    .onSubmit {
                        commitRawQueryOrTopMatch()
                    }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                Haptics.light()
                showingContactPicker = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 28, height: 28)
                    .background(Color(uiColor: .tertiarySystemFill), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("添加联系人")
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .frame(minHeight: 46)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
    }

    private var searchPreviewList: some View {
        List {
            if searchMatches.isEmpty {
                Button {
                    commitRawQueryOrTopMatch()
                } label: {
                    HStack(spacing: 12) {
                        ContactAvatarView(initials: "", size: 40, isUnknownCaller: true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(trimmedQuery)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(smsGreen)
                            Text("添加此号码作为收件人")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
                .listRowBackground(Color.clear)
            } else {
                ForEach(searchMatches) { contact in
                    let isExpanded = expandedContactID == contact.id
                    let phones = contact.allPhoneNumbers

                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 12) {
                            Button {
                                addRecipient(name: contact.name, phone: contact.phoneNumber)
                            } label: {
                                HStack(spacing: 12) {
                                    ContactAvatarView(contact: contact, size: 40, forceCircle: true)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(highlightedMatchText(contact.name, query: trimmedQuery))
                                            .font(.body)
                                            .foregroundStyle(smsGreen)
                                            .lineLimit(1)

                                        Text(contact.phoneNumber)
                                            .font(.subheadline)
                                            .foregroundStyle(smsGreen.opacity(0.88))
                                            .lineLimit(1)
                                    }
                                    .alignmentGuide(.listRowSeparatorLeading) { d in d[.leading] }

                                    Spacer(minLength: 8)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if phones.count > 1 {
                                Button {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        expandedContactID = isExpanded ? nil : contact.id
                                    }
                                } label: {
                                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 24, height: 24)
                                        .background(Color(uiColor: .tertiarySystemFill), in: Circle())
                                }
                                .buttonStyle(.plain)
                            } else {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 24, height: 24)
                                    .background(Color(uiColor: .tertiarySystemFill), in: Circle())
                                    .allowsHitTesting(false)
                            }
                        }
                        .padding(.vertical, 6)

                        if isExpanded && phones.count > 1 {
                            VStack(spacing: 0) {
                                ForEach(phones) { entry in
                                    Button {
                                        addRecipient(name: contact.name, phone: entry.number)
                                    } label: {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(entry.label)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                                Text(entry.number)
                                                    .font(.subheadline)
                                                    .foregroundStyle(smsGreen)
                                            }
                                            Spacer()
                                        }
                                        .padding(.leading, 52)
                                        .padding(.vertical, 8)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                    .listRowBackground(Color.clear)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }

    private var composerBar: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(alignment: .bottom, spacing: 10) {
                Button {
                    Haptics.light()
                    showingContactPicker = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(width: 38, height: 38)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)

                HStack(alignment: .bottom, spacing: 8) {
                    TextField("", text: $messageText, axis: .vertical)
                        .focused($focusedField, equals: .message)
                        .lineLimit(1...5)
                        .padding(.leading, 14)
                        .padding(.vertical, 9)

                    if canSend {
                        Button {
                            sendMessageNow()
                        } label: {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 30, height: 30)
                                .background(smsGreen, in: Circle())
                        }
                        .padding(.trailing, 5)
                        .padding(.bottom, 4)
                    } else {
                        Image(systemName: "waveform")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 30, height: 30)
                            .padding(.trailing, 5)
                            .padding(.bottom, 4)
                    }
                }
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
    }

    private func addRecipient(name: String, phone: String) {
        let trimmedPhone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPhone.isEmpty else { return }
        let normalized = AppStore.normalizeDigits(trimmedPhone)
        let alreadyAdded = recipients.contains {
            let existing = AppStore.normalizeDigits($0.phone)
            return !normalized.isEmpty ? (existing == normalized) : ($0.phone == trimmedPhone)
        }
        if !alreadyAdded {
            Haptics.light()
            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                recipients.append(RecipientChip(name: name, phone: trimmedPhone))
            }
        }
        queryText = ""
        highlightedChipID = nil
        expandedContactID = nil
    }

    private func commitRawQueryOrTopMatch() {
        let q = trimmedQuery
        guard !q.isEmpty else { return }
        if let first = searchMatches.first {
            addRecipient(name: first.name, phone: first.phoneNumber)
        } else {
            let matched = store.contact(matching: q)
            addRecipient(name: matched?.name ?? q, phone: matched?.phoneNumber ?? q)
        }
    }

    private func sendMessageNow() {
        if !trimmedQuery.isEmpty {
            commitRawQueryOrTopMatch()
        }
        guard !recipients.isEmpty else { return }
        let body = messageText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }

        let targetPairs = recipients.map { (name: $0.name, phone: $0.phone) }
        let convID = store.startOrOpenMultiRecipientConversation(
            recipients: targetPairs,
            initialText: body
        )
        dismiss()
        onOpenConversation(convID)
    }

    private func highlightedMatchText(_ source: String, query: String) -> AttributedString {
        var attr = AttributedString(source)
        if let range = attr.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) {
            attr[range].font = .body.weight(.bold)
        }
        return attr
    }
}
