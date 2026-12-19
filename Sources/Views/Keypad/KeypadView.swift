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
        // 多设备全尺寸自适应（iPhone 18 Pro 402×874 / iPhone Duo 外屏 466×678 / iPhone Duo 内屏 669×951）：
        // - 直板机：精确还原 78pt 按键、25pt 列距、17.5pt 行距、94pt 底栏抬高；
        // - iPhone Duo（右侧竖排 Tab 栏 + 紧凑纵高）：按安全区真实宽高自动收敛按键与间距，去掉无意义的底部假留白，保持平衡居中！
        GeometryReader { geo in
            let usableW = geo.size.width
            let usableH = geo.size.height
            let hasSideRail = geo.safeAreaInsets.trailing >= 44
            let isCompactHeight = usableH < 680

            let maxKeyByWidth = floor((usableW - 56) / 3.64)
            let maxKeyByHeight: CGFloat = (hasSideRail && isCompactHeight)
                ? min(70, floor((usableH - 180) / 5.9))
                : floor((usableH - (hasSideRail ? 156 : 220)) / 5.75)
            let keySize = min(78, max(56, min(maxKeyByWidth, maxKeyByHeight)))
            let colSpacing = (keySize * (25.0 / 78.0)).rounded()
            let rowSpacing = (keySize * (17.5 / 78.0)).rounded()
            let headerHeight: CGFloat = isCompactHeight ? 56 : 70
            let bottomLift: CGFloat = hasSideRail
                ? max(16, usableH * 0.035)
                : min(94, max(20, usableH * 0.125))

            VStack(spacing: 0) {
                GatewayStatusPillButton(
                    latencyMs: store.gateway.relayLatencyMs,
                    imsRegistered: store.gateway.imsRegistered,
                    inToolbar: false
                ) {
                    store.showingDeviceSheet = true
                }
                .padding(.top, hasSideRail ? 12 : 8)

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
                        Color.clear
                            .frame(width: keySize, height: keySize)

                        KeypadCallGlassButton(buttonSize: keySize) {
                            triggerCall()
                        }

                        KeypadBackspaceSlot(dialState: dialState, buttonSize: keySize)
                    }
                }
                .padding(.bottom, bottomLift)

                if hasSideRail {
                    Spacer(minLength: 4)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .systemBackground))
        }
        .onAppear {
            DTMFTonePlayer.warmUp()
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
