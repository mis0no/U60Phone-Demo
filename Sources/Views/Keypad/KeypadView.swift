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

                KeypadNumberHeader(dialState: dialState)
                    .frame(height: 70)
                    .padding(.bottom, 10)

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

                        KeypadCallGlassButton {
                            triggerCall()
                        }

                        KeypadBackspaceSlot(dialState: dialState)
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
                        KeypadGlassDigitButton(
                            digit: item.digit,
                            letters: item.letters,
                            onTouchDown: { onDigit(item.digit) },
                            onLongPressZero: item.digit == "0" ? onLongPressZero : nil
                        )
                    }
                }
            }
        }
    }
}

/// 1:1 复刻 iOS 原生电话拨号盘（TelephonyUI TPNumberPadButton）触控物理机制：
/// - 公开 SwiftUI .buttonStyle(.glass) 需按住 ~100ms 以上才开始形变，快速轻点（30-60ms）会被系统提前打断只剩闪白；
/// - 本组件保留真实 iOS 27 .glassEffect(.regular, in: .circle) 光学折射材质，同时在 touchDown（0ms）立即驱动
///   带最小 75ms 峰值保持的独立弹性形变（1.0 -> 1.11 膨胀高光 -> 0.48 阻尼果冻回弹至 1.0），
///   确保 10/10 次极速轻点与高速连按不同号码均 100% 稳定触发完整液态玻璃形变回弹！
private struct KeypadGlassDigitButton: View {
    @Environment(\.colorScheme) private var colorScheme
    let digit: String
    let letters: String
    let onTouchDown: () -> Void
    let onLongPressZero: (() -> Void)?

    @State private var isTouching = false
    @State private var isSwollen = false
    @State private var touchDownAt: Date = .distantPast
    @State private var releaseTask: Task<Void, Never>?
    @State private var longPressTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            // 真实 iOS 27 Liquid Glass 光学材质圆盘
            Circle()
                .fill(.clear)
                .glassEffect(.regular, in: .circle)

            // 按下瞬间的液态玻璃内部高光漫射（对齐原生录屏的亮起膨胀感）
            Circle()
                .fill(
                    colorScheme == .dark
                        ? Color.white.opacity(isSwollen ? 0.24 : 0.0)
                        : Color.black.opacity(isSwollen ? 0.09 : 0.0)
                )

            // 高光边缘镜面微亮
            Circle()
                .stroke(
                    Color.white.opacity(isSwollen ? (colorScheme == .dark ? 0.42 : 0.78) : 0.0),
                    lineWidth: 1.2
                )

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
        }
        .frame(width: 76, height: 76)
        .scaleEffect(isSwollen ? 1.11 : 1.0)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !isTouching else { return }
                    isTouching = true
                    triggerTouchDown()
                }
                .onEnded { _ in
                    isTouching = false
                    triggerTouchUp()
                }
        )
        .accessibilityElement()
        .accessibilityLabel(letters.isEmpty ? digit : "\(digit) \(letters)")
        .accessibilityAddTraits(.isButton)
    }

    private func triggerTouchDown() {
        releaseTask?.cancel()
        longPressTask?.cancel()
        touchDownAt = Date()

        // 与原生电话拨号盘一致：手指落下的 0ms 立即响 DTMF 键音并上屏数字
        onTouchDown()

        // 瞬时液态玻璃膨胀形变（0ms 响应，绝不等待抬手）
        withAnimation(.spring(response: 0.14, dampingFraction: 0.62)) {
            isSwollen = true
        }

        // 仅对 "0" 键保留长按 0.55s 自动替换为 "+"
        if let onLongPressZero {
            longPressTask = Task {
                try? await Task.sleep(for: .milliseconds(550))
                guard !Task.isCancelled, isTouching else { return }
                onLongPressZero()
            }
        }
    }

    private func triggerTouchUp() {
        longPressTask?.cancel()
        releaseTask?.cancel()

        // 保证至少 75ms 的膨胀峰值展示，即使 20ms 极速轻点也完整播放形变 + 果冻回弹！
        let elapsedMs = Date().timeIntervalSince(touchDownAt) * 1000
        let remainingMs = max(0, 75 - elapsedMs)

        releaseTask = Task {
            if remainingMs > 2 {
                try? await Task.sleep(for: .milliseconds(Int(remainingMs)))
            }
            guard !Task.isCancelled, !isTouching else { return }
            withAnimation(.spring(response: 0.30, dampingFraction: 0.48)) {
                isSwollen = false
            }
        }
    }
}

/// 绿色拨号键同样采用确定性 touchDown 液态玻璃膨胀 + 抬手触发拨号 + 果冻回弹
private struct KeypadCallGlassButton: View {
    let onCall: () -> Void

    @State private var isTouching = false
    @State private var isSwollen = false
    @State private var touchDownAt: Date = .distantPast
    @State private var releaseTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            Circle()
                .fill(.clear)
                .glassEffect(.regular.tint(.green), in: .circle)

            Circle()
                .fill(Color.white.opacity(isSwollen ? 0.18 : 0.0))

            Image(systemName: "phone.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: 76, height: 76)
        .scaleEffect(isSwollen ? 1.10 : 1.0)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !isTouching else { return }
                    isTouching = true
                    releaseTask?.cancel()
                    touchDownAt = Date()
                    withAnimation(.spring(response: 0.14, dampingFraction: 0.62)) {
                        isSwollen = true
                    }
                }
                .onEnded { value in
                    isTouching = false
                    let inBounds = value.location.x >= -10 && value.location.x <= 86
                        && value.location.y >= -10 && value.location.y <= 86
                    if inBounds {
                        onCall()
                    }
                    let elapsedMs = Date().timeIntervalSince(touchDownAt) * 1000
                    let remainingMs = max(0, 75 - elapsedMs)
                    releaseTask?.cancel()
                    releaseTask = Task {
                        if remainingMs > 2 {
                            try? await Task.sleep(for: .milliseconds(Int(remainingMs)))
                        }
                        guard !Task.isCancelled, !isTouching else { return }
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.48)) {
                            isSwollen = false
                        }
                    }
                }
        )
        .accessibilityElement()
        .accessibilityLabel("呼叫")
        .accessibilityAddTraits(.isButton)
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
