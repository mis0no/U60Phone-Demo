import SwiftUI
import UIKit
import AudioToolbox

struct KeypadTabView: View {
    @Environment(VoxoraStore.self) private var store
    @State private var dialedNumber: String = ""
    @State private var overrideLineID: String? = nil

    private let rows: [[(String, String)]] = [
        [("1", ""), ("2", "ABC"), ("3", "DEF")],
        [("4", "GHI"), ("5", "JKL"), ("6", "MNO")],
        [("7", "PQRS"), ("8", "TUV"), ("9", "WXYZ")],
        [("*", ""), ("0", "+"), ("#", "")]
    ]

    private var activeVoicePair: (gateway: GatewayDevice, line: SIMLine)? {
        if let overrideLineID,
           let matched = store.allAvailableSIMLines.first(where: { $0.line.id == overrideLineID }) {
            return matched
        }
        return store.resolvedLine(for: store.defaultVoiceBinding)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 顶部当前拨号 SIM / 网关选择胶囊
                Menu {
                    ForEach(store.allAvailableSIMLines, id: \.line.id) { pair in
                        Button {
                            overrideLineID = pair.line.id
                        } label: {
                            let isSelected = activeVoicePair?.line.id == pair.line.id
                            Label(
                                "\(pair.line.shortDisplayLabel) · \(pair.gateway.reportedSystemName) (\(pair.gateway.status.rawValue))",
                                systemImage: isSelected ? "checkmark" : pair.gateway.gatewayType.symbolName
                            )
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(activeVoicePair?.gateway.status.color ?? .red)
                            .frame(width: 8, height: 8)
                        Text(activeVoicePair.map { "\($0.line.shortDisplayLabel) · \($0.gateway.reportedSystemName)" } ?? "未选择拨号卡")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.primary)
                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .glassEffect(.regular.interactive(), in: .capsule)
                }
                .padding(.top, 12)

                if let warn = store.lineSelectionWarning(for: store.defaultVoiceBinding), overrideLineID == nil {
                    Text(warn)
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .padding(.top, 6)
                }

                Spacer(minLength: 8)

                // 号码显示（30–36pt 规范层级）
                VStack(spacing: 4) {
                    Text(dialedNumber.isEmpty ? " " : PhoneNumberHelper.formatDisplay(dialedNumber))
                        .font(.system(size: 34, weight: .regular).monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, 24)
                        .contextMenu {
                            if !dialedNumber.isEmpty {
                                Button("复制号码") {
                                    UIPasteboard.general.string = dialedNumber
                                }
                            }
                            if let pasted = UIPasteboard.general.string, !pasted.isEmpty {
                                Button("粘贴号码") {
                                    dialedNumber = pasted.filter { $0.isNumber || $0 == "+" || $0 == "*" || $0 == "#" }
                                }
                            }
                        }

                    if let contactName = store.lookupContactName(for: dialedNumber) {
                        Text(contactName)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.tint)
                    } else {
                        Text(" ")
                            .font(.subheadline)
                    }
                }
                .frame(height: 66)
                .padding(.bottom, 12)

                // 3×4 拨号按键网格
                VStack(spacing: 16) {
                    ForEach(rows.indices, id: \.self) { r in
                        HStack(spacing: 24) {
                            ForEach(rows[r], id: \.0) { digit, letters in
                                Button {
                                    playKeyTone(digit)
                                    dialedNumber.append(digit)
                                } label: {
                                    VStack(spacing: 0) {
                                        Text(digit)
                                            .font(.system(size: 32, weight: .regular))
                                            .foregroundStyle(.primary)
                                        if !letters.isEmpty {
                                            Text(letters)
                                                .font(.system(size: 9.5, weight: .bold))
                                                .tracking(1.4)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .frame(width: 76, height: 76)
                                }
                                .buttonStyle(.plain)
                                .glassEffect(.regular.interactive(), in: .circle)
                                .simultaneousGesture(
                                    LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                                        if digit == "0" {
                                            if dialedNumber.hasSuffix("0") { dialedNumber.removeLast() }
                                            dialedNumber.append("+")
                                        }
                                    }
                                )
                            }
                        }
                    }

                    // 呼叫与退格行
                    HStack(spacing: 24) {
                        Color.clear.frame(width: 76, height: 76)

                        Button {
                            if dialedNumber.isEmpty {
                                if let last = store.callRecords.first {
                                    dialedNumber = last.phoneNumber.filter { $0.isNumber || $0 == "+" }
                                }
                            } else {
                                store.placeCall(
                                    to: dialedNumber,
                                    explicitGatewayID: activeVoicePair?.gateway.id,
                                    explicitSIMLineID: activeVoicePair?.line.id
                                )
                            }
                        } label: {
                            Image(systemName: "phone.fill")
                                .font(.system(size: 30, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 76, height: 76)
                                .glassEffect(.regular.tint(.green).interactive(), in: .circle)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("呼叫")

                        Group {
                            if !dialedNumber.isEmpty {
                                Button {
                                    dialedNumber.removeLast()
                                } label: {
                                    Image(systemName: "delete.left.fill")
                                        .font(.system(size: 24))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 76, height: 76)
                                }
                                .buttonStyle(.plain)
                                .simultaneousGesture(
                                    LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                                        dialedNumber = ""
                                    }
                                )
                            } else {
                                Color.clear.frame(width: 76, height: 76)
                            }
                        }
                    }
                }
                .padding(.bottom, 24)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .systemBackground))
        }
    }

    private func playKeyTone(_ digit: String) {
        let map: [String: SystemSoundID] = [
            "0": 1200, "1": 1201, "2": 1202, "3": 1203, "4": 1204,
            "5": 1205, "6": 1206, "7": 1207, "8": 1208, "9": 1209,
            "*": 1210, "#": 1211
        ]
        if let id = map[digit] {
            AudioServicesPlaySystemSound(id)
        }
    }
}
