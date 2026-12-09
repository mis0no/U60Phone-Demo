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
        // 严格按实测 iOS 27 原生拨号键盘截图（393×856pt 基准）精确定位：
        // Row 1 顶缘 227.4pt (26.6%)，按键直径 76pt，列距 24pt，行距 17pt，绿键底缘 682.3pt（距悬浮底栏顶缘 ~86-92pt）
        GeometryReader { geo in
            let bottomLift = min(86, max(18, geo.size.height * 0.12))

            VStack(spacing: 0) {
                // 顶部单层液态玻璃状态胶囊（延迟三色动态圆点：<80ms 绿 / 80-180ms 黄 / >180ms 红）
                GatewayStatusPillButton(
                    latencyMs: store.gateway.relayLatencyMs,
                    imsRegistered: store.gateway.imsRegistered,
                    inToolbar: false
                ) {
                    store.showingDeviceSheet = true
                }
                .padding(.top, 8)

                // 上方弹性留白：将拨号矩阵自然锚定到 iOS 27 原生高度，彻底解决偏上问题
                Spacer(minLength: 8)

                // 号码显示与动态匹配区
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
                .padding(.bottom, 10)

                // 严格按实测像素尺寸构建 12 键 + 拨号键液态玻璃矩阵（直径 76pt / 列距 24pt / 行距 17pt）
                GlassEffectContainer(spacing: 20) {
                    VStack(spacing: 17) {
                        ForEach(keys.indices, id: \.self) { rowIndex in
                            HStack(spacing: 24) {
                                ForEach(keys[rowIndex], id: \.digit) { item in
                                    keypadCircleButton(digit: item.digit, letters: item.letters)
                                }
                            }
                        }

                        // 底部行：空白占位 + 绿色液态玻璃拨号键 + 退格键
                        HStack(spacing: 24) {
                            Color.clear
                                .frame(width: 76, height: 76)

                            Button {
                                triggerCall()
                            } label: {
                                Image(systemName: "phone.fill")
                                    .font(.system(size: 30, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 76, height: 76)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .glassEffect(.regular.tint(.green).interactive(), in: .circle)

                            Group {
                                if !dialedNumber.isEmpty {
                                    Button {
                                        Haptics.light()
                                        dialedNumber.removeLast()
                                    } label: {
                                        Image(systemName: "delete.left.fill")
                                            .font(.system(size: 24, weight: .medium))
                                            .foregroundStyle(.secondary)
                                            .frame(width: 76, height: 76)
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
                                        .frame(width: 76, height: 76)
                                }
                            }
                        }
                    }
                }
                .padding(.bottom, bottomLift)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .systemBackground))
        }
    }

    @ViewBuilder
    private func keypadCircleButton(digit: String, letters: String) -> some View {
        // 将 .glassEffect(.regular.interactive(), in: .circle) 直接提升到 Button 外层，
        // 且仅在 "0" 上挂载长按输入 "+" 手势，彻底消除其余 11 颗按键的手势冲突，连按稳定触发原生液态玻璃扩张高光
        let baseButton = Button {
            Haptics.light()
            DTMFTonePlayer.play(for: digit)
            dialedNumber.append(digit)
        } label: {
            VStack(spacing: 0) {
                if digit == "*" {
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
            .frame(width: 76, height: 76)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)

        if digit == "0" {
            baseButton.simultaneousGesture(
                LongPressGesture(minimumDuration: 0.5).onEnded { _ in
                    Haptics.medium()
                    if dialedNumber.hasSuffix("0") {
                        dialedNumber.removeLast()
                    }
                    dialedNumber.append("+")
                }
            )
        } else {
            baseButton
        }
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
