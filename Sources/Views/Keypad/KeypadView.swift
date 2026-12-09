import SwiftUI
import UIKit

struct KeypadView: View {
    @Environment(AppStore.self) private var store
    @State private var dialedNumber: String = ""

    private let keys: [[(digit: String, letters: String)]] = [
        [("1", ""), ("2", "ABC"), ("3", "DEF")],
        [("4", "GHI"), ("5", "JKL"), ("6", "MNO")],
        [("7", "PQRS"), ("8", "TUV"), ("9", "WXYZ")],
        [("*", ""), ("0", "+"), ("#", "")]
    ]

    private var matchedContact: PhoneContact? {
        store.contact(matching: dialedNumber)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 仅保留顶部单层状态胶囊，去掉冗余文字提示
                GatewayStatusPillButton(
                    latencyMs: store.gateway.relayLatencyMs,
                    imsRegistered: store.gateway.imsRegistered,
                    inToolbar: false
                ) {
                    store.showingDeviceSheet = true
                }
                .padding(.top, 6)

                // 号码显示与动态匹配区（紧凑高度，使整个拨号键盘整体上移对齐 iOS 27 参考图 3）
                VStack(spacing: 6) {
                    Text(dialedNumber.isEmpty ? " " : formattedDisplay(dialedNumber))
                        .font(.system(size: 36, weight: .regular, design: .default))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.45)
                        .padding(.horizontal, 28)
                        .contextMenu {
                            if !dialedNumber.isEmpty {
                                Button("复制号码") {
                                    UIPasteboard.general.string = dialedNumber
                                    store.showToast("已复制号码")
                                }
                            }
                            if let pasted = UIPasteboard.general.string, !pasted.isEmpty {
                                Button("粘贴号码") {
                                    dialedNumber = pasted.filter { $0.isNumber || $0 == "+" || $0 == "*" || $0 == "#" }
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
                            Text("\(contact.name) · \(contact.region)")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.blue)
                        }
                        .buttonStyle(.plain)
                    } else if !dialedNumber.isEmpty {
                        Button("发送短信给此号码") {
                            _ = store.startOrOpenConversation(recipient: dialedNumber, initialText: "")
                            store.selectedTab = .messages
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.blue)
                    } else {
                        // 空态占位不展示文字，保持与系统拨号盘一致的纯净留白
                        Color.clear
                            .frame(height: 18)
                    }
                }
                .frame(height: 76)
                .padding(.top, 18)
                .padding(.bottom, 12)

                // 上移对齐系统拨号盘高度的 12 键液态玻璃矩阵
                GlassEffectContainer(spacing: 18) {
                    VStack(spacing: 14) {
                        ForEach(keys.indices, id: \.self) { rowIndex in
                            HStack(spacing: 22) {
                                ForEach(keys[rowIndex], id: \.digit) { item in
                                    keypadCircleButton(digit: item.digit, letters: item.letters)
                                }
                            }
                        }

                        // 底部行：空白占位 + 绿色液态玻璃拨号键 + 退格键
                        HStack(spacing: 22) {
                            Color.clear
                                .frame(width: 78, height: 78)

                            Button {
                                triggerCall()
                            } label: {
                                Image(systemName: "phone.fill")
                                    .font(.system(size: 31, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 78, height: 78)
                                    .glassEffect(.regular.tint(.green).interactive(), in: .circle)
                            }
                            .buttonStyle(.plain)

                            Group {
                                if !dialedNumber.isEmpty {
                                    Button {
                                        Haptics.light()
                                        dialedNumber.removeLast()
                                    } label: {
                                        Image(systemName: "delete.left.fill")
                                            .font(.system(size: 24, weight: .medium))
                                            .foregroundStyle(.secondary)
                                            .frame(width: 78, height: 78)
                                    }
                                    .buttonStyle(.plain)
                                    .simultaneousGesture(
                                        LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                                            Haptics.medium()
                                            dialedNumber = ""
                                        }
                                    )
                                } else {
                                    Color.clear
                                        .frame(width: 78, height: 78)
                                }
                            }
                        }
                        .padding(.top, 6)
                    }
                }

                // 底部留出系统原生的呼吸空间（使整体视觉重心严格匹配参考图 3）
                Spacer(minLength: 56)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .systemBackground))
        }
    }

    private func keypadCircleButton(digit: String, letters: String) -> some View {
        Button {
            Haptics.light()
            DTMFTonePlayer.play(for: digit)
            dialedNumber.append(digit)
        } label: {
            VStack(spacing: 0) {
                if digit == "*" {
                    // 按参考图 3 校准居中 6 芒星号：略小于右侧 31pt 井号，视觉重心完全一致
                    SixSpokeAsteriskShape()
                        .stroke(Color.primary, style: StrokeStyle(lineWidth: 2.1, lineCap: .round))
                        .frame(width: 18, height: 18)
                } else {
                    Text(digit)
                        .font(.system(size: digit == "#" ? 31 : 34, weight: .regular))
                        .foregroundStyle(.primary)
                }

                if !letters.isEmpty {
                    Text(letters)
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1.6)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 78, height: 78)
            .glassEffect(.regular.interactive(), in: .circle)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                if digit == "0" {
                    Haptics.medium()
                    if dialedNumber.hasSuffix("0") {
                        dialedNumber.removeLast()
                    }
                    dialedNumber.append("+")
                }
            }
        )
    }

    private func triggerCall() {
        if dialedNumber.isEmpty {
            if let lastOut = store.callRecords.first(where: { $0.direction == .outgoing }) {
                Haptics.light()
                dialedNumber = lastOut.phoneNumber
            }
            return
        }
        store.startOutgoingCall(number: dialedNumber)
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
