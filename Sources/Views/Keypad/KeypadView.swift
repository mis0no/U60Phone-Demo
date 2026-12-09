import SwiftUI
import Observation
import UIKit

/// 独立隔离拨号输入状态：输入号码时仅刷新顶部号码显示与退格键，
/// 彻底避免重绘下方 GlassEffectContainer 与 12 颗液态玻璃按键导致连按回弹动效被打断！
@MainActor
@Observable
private final class KeypadDialState {
    var dialedNumber: String = ""
}

struct KeypadView: View {
    @Environment(AppStore.self) private var store
    @State private var dialState = KeypadDialState()

    var body: some View {
        // 严格按实测 iOS 27 原生拨号键盘截图（393×856pt 基准）精确定位：
        // Row 1 顶缘 227.4pt (26.6%)，按键直径 76pt，列距 24pt，行距 17pt，绿键底缘 682.3pt
        GeometryReader { geo in
            let bottomLift = min(86, max(18, geo.size.height * 0.12))

            VStack(spacing: 0) {
                GatewayStatusPillButton(
                    latencyMs: store.gateway.relayLatencyMs,
                    imsRegistered: store.gateway.imsRegistered,
                    inToolbar: false
                ) {
                    store.showingDeviceSheet = true
                }
                .padding(.top, 8)

                Spacer(minLength: 8)

                // 仅此子视图订阅 dialState.dialedNumber
                KeypadNumberHeader(dialState: dialState)
                    .frame(height: 70)
                    .padding(.bottom, 10)

                // 12 键 + 拨号键液态玻璃矩阵（零状态依赖，绝不因打字重绘而中断液态玻璃物理回弹引擎）
                GlassEffectContainer(spacing: 20) {
                    VStack(spacing: 17) {
                        KeypadDigitGrid(
                            onDigit: { digit in
                                Haptics.light()
                                DTMFTonePlayer.play(for: digit)
                                dialState.dialedNumber.append(digit)
                            },
                            onLongPressZero: {
                                Haptics.medium()
                                if dialState.dialedNumber.hasSuffix("0") {
                                    dialState.dialedNumber.removeLast()
                                }
                                dialState.dialedNumber.append("+")
                            }
                        )

                        HStack(spacing: 24) {
                            Color.clear
                                .frame(width: 76, height: 76)

                            Button {
                                triggerCall()
                            } label: {
                                Image(systemName: "phone.fill")
                                    .font(.system(size: 30, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                            .frame(width: 76, height: 76)
                            .buttonStyle(.glassProminent)
                            .tint(.green)
                            .buttonBorderShape(.circle)

                            KeypadBackspaceSlot(dialState: dialState)
                        }
                    }
                }
                .padding(.bottom, bottomLift)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .systemBackground))
        }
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

private struct KeypadNumberHeader: View {
    @Environment(AppStore.self) private var store
    let dialState: KeypadDialState

    private var matchedContact: PhoneContact? {
        store.contact(matching: dialState.dialedNumber)
    }

    var body: some View {
        VStack(spacing: 4) {
            Text(dialState.dialedNumber.isEmpty ? " " : formattedDisplay(dialState.dialedNumber))
                .font(.system(size: 36, weight: .regular, design: .default))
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
                    Text("\(contact.name) · \(contact.region)")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.blue)
                }
                .buttonStyle(.plain)
            } else if !dialState.dialedNumber.isEmpty {
                Button("发送短信给此号码") {
                    _ = store.startOrOpenConversation(recipient: dialState.dialedNumber, initialText: "")
                    store.selectedTab = .messages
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
    let onDigit: (String) -> Void
    let onLongPressZero: () -> Void

    private let keys: [[(digit: String, letters: String)]] = [
        [("1", ""), ("2", "ABC"), ("3", "DEF")],
        [("4", "GHI"), ("5", "JKL"), ("6", "MNO")],
        [("7", "PQRS"), ("8", "TUV"), ("9", "WXYZ")],
        [("*", ""), ("0", "+"), ("#", "")]
    ]

    var body: some View {
        VStack(spacing: 17) {
            ForEach(keys.indices, id: \.self) { rowIndex in
                HStack(spacing: 24) {
                    ForEach(keys[rowIndex], id: \.digit) { item in
                        digitButton(digit: item.digit, letters: item.letters)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func digitButton(digit: String, letters: String) -> some View {
        // 使用苹果原生 .buttonStyle(.glass) + .buttonBorderShape(.circle)，
        // 且整个 KeypadDigitGrid 不读取 dialedNumber，每次轻点/连按均 100% 稳定触发系统液态玻璃回弹高光
        let button = Button {
            onDigit(digit)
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
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 76, height: 76)
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)

        if digit == "0" {
            button.simultaneousGesture(
                LongPressGesture(minimumDuration: 0.55).onEnded { _ in
                    onLongPressZero()
                }
            )
        } else {
            button
        }
    }
}

private struct KeypadBackspaceSlot: View {
    let dialState: KeypadDialState

    var body: some View {
        Group {
            if !dialState.dialedNumber.isEmpty {
                Button {
                    Haptics.light()
                    dialState.dialedNumber.removeLast()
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
                        dialState.dialedNumber = ""
                    }
                )
            } else {
                Color.clear
                    .frame(width: 76, height: 76)
            }
        }
    }
}
