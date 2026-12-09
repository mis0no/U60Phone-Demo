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
        // 移除外层 NavigationStack，根治顶部出现幽灵搜索栏并让拨号盘自然上移至 iOS 27 原生高度
        VStack(spacing: 0) {
            // 顶部单层液态玻璃状态胶囊（延迟三色动态圆点：<80ms 绿 / 80-180ms 黄 / >180ms 红）
            GatewayStatusPillButton(
                latencyMs: store.gateway.relayLatencyMs,
                imsRegistered: store.gateway.imsRegistered,
                inToolbar: false
            ) {
                store.showingDeviceSheet = true
            }
            .padding(.top, 10)

            // 号码显示与动态匹配区（紧凑上移，严格对齐系统电话拨号盘比例）
            VStack(spacing: 4) {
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
                    Color.clear
                        .frame(height: 18)
                }
            }
            .frame(height: 70)
            .padding(.top, 8)
            .padding(.bottom, 10)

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
                    .padding(.top, 4)
                }
            }

            // 底部留出系统原生的呼吸空间（让整体拨号键盘视觉重心上移对齐 iOS 27 参考图 3）
            Spacer(minLength: 92)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground))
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
