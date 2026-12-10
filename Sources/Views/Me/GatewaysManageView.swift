import SwiftUI

struct GatewaysManageView: View {
    @Environment(VoxoraStore.self) private var store
    @State private var showPairingSheet = false

    var body: some View {
        List {
            Section {
                Button {
                    showPairingSheet = true
                } label: {
                    Label("确认新网关 6 位一次性加入码", systemImage: "qrcode.viewfinder")
                        .font(.body.weight(.semibold))
                }
            } footer: {
                Text("新安卓网关或 Linux 网关登录后生成一次性 6 位加入码（5 分钟有效），由同账号有权限的 iPhone 确认授权后分配独立身份与密钥。")
            }

            ForEach(store.gateways) { gw in
                Section {
                    HStack {
                        Image(systemName: gw.gatewayType.symbolName)
                            .font(.title3)
                            .foregroundStyle(.blue)
                            .frame(width: 28)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(gw.reportedSystemName)
                                .font(.headline)
                            Text("\(gw.gatewayType.rawValue) · \(gw.hardwareAdapterNote)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(gw.status.rawValue)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(gw.status.color)
                    }

                    LabeledContent("系统/固件", value: gw.firmwareOrOSVersion)
                    LabeledContent("云端中继延迟", value: gw.status == .online ? "\(gw.relayLatencyMs) ms" : "离线")
                    LabeledContent("音频增益（本机保存）", value: String(format: "上行 %+.1fdB / 下行 %+.1fdB", gw.uplinkGainDB, gw.downlinkGainDB))

                    // 网关 SIM 卡清单
                    ForEach(gw.simLines) { sim in
                        HStack {
                            Image(systemName: "simcard.fill")
                                .foregroundStyle(sim.isRemoved ? .red : .secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(sim.shortDisplayLabel) · \(sim.phoneNumber)")
                                    .font(.subheadline.weight(.medium))
                                Text("归属地：\(sim.regionLabel) · 信号 \(sim.signalBars)/4 格")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if sim.isRemoved {
                                Text("已拔出")
                                    .font(.caption2)
                                    .foregroundStyle(.red)
                            }
                        }
                    }

                    // 网关未接来电自动留言策略（默认关闭，15/20/30/45/60s 可选，最长 2 分钟）
                    Toggle("未接自动语音信箱（最长 2 分钟）", isOn: Binding(
                        get: { gw.voicemailAutoAnswer },
                        set: { store.updateGatewayVoicemailConfig(gatewayID: gw.id, enabled: $0, delaySeconds: gw.voicemailDelaySeconds) }
                    ))

                    if gw.voicemailAutoAnswer {
                        Picker("初始等待时长", selection: Binding(
                            get: { gw.voicemailDelaySeconds },
                            set: { store.updateGatewayVoicemailConfig(gatewayID: gw.id, enabled: gw.voicemailAutoAnswer, delaySeconds: $0) }
                        )) {
                            ForEach([15, 20, 30, 45, 60], id: \.self) { sec in
                                Text("\(sec) 秒").tag(sec)
                            }
                        }
                    }

                    HStack {
                        if gw.status == .online || gw.status == .offline {
                            Button(gw.status == .online ? "模拟网关离线" : "恢复网关在线") {
                                store.toggleGatewayOnlineDemo(gw.id)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }

                        Spacer()

                        if gw.status != .revoked {
                            Button("撤销授权", role: .destructive) {
                                store.revokeGateway(gw.id)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                } header: {
                    Text(gw.reportedSystemName)
                } footer: {
                    if gw.status == .revoked {
                        Text("已撤销授权的旧网关已停止自动抢占连接，需重新登录并走 6 位码加入流程，不会与新设备交替互踢。")
                            .foregroundStyle(.red)
                    }
                }
            }
        }
        .navigationTitle("网关与 SIM 管理")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPairingSheet) {
            GatewayPairingConfirmSheet()
        }
    }
}

/// 6 位一次性网关加入码确认页（实时倒计时、5 分钟严格失效清空、防重放、绝不写日志）
private struct GatewayPairingConfirmSheet: View {
    @Environment(VoxoraStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var enteredCode: String = ""
    @State private var feedbackMessage: String?
    @State private var feedbackIsError: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                if let challenge = store.activePairingChallenge {
                    TimelineView(.periodic(from: Date(), by: 1.0)) { ctx in
                        let remain = challenge.remainingSeconds(at: ctx.date)
                        Section("待确认的网关加入申请") {
                            LabeledContent("设备上报名称", value: challenge.gatewayReportedName)
                            LabeledContent("网关类型", value: challenge.gatewayType.rawValue)
                            LabeledContent("适配说明", value: challenge.hardwareAdapterNote)
                            LabeledContent("剩余有效期") {
                                Text(remain > 0 ? TimeFormatHelper.timerString(seconds: remain) : "已过期（已自动拒绝）")
                                    .font(.body.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(remain > 60 ? .green : .red)
                            }
                            if remain > 0, let evalHint = store.ephemeralEvaluationCodeHint {
                                LabeledContent("评估模式网关端临时显示码") {
                                    Text(evalHint)
                                        .font(.headline.monospacedDigit())
                                        .foregroundStyle(.blue)
                                }
                            }
                        }
                        .onChange(of: remain) { _, newRemain in
                            if newRemain <= 0 {
                                store.activePairingChallenge = nil
                                store.ephemeralEvaluationCodeHint = nil
                                enteredCode = ""
                                feedbackIsError = true
                                feedbackMessage = "加入码已到期并自动清除展示，服务端已在到期边界严格拒绝使用。"
                            }
                        }
                    }

                    Section("输入网关屏幕上显示的 6 位加入码") {
                        TextField("6 位数字加入码", text: $enteredCode)
                            .keyboardType(.numberPad)
                            .font(.title3.monospacedDigit())

                        Button {
                            let res = store.confirmGatewayPairing(enteredCode: enteredCode)
                            switch res {
                            case .success(let gw):
                                feedbackIsError = false
                                feedbackMessage = "已成功授权「\(gw.reportedSystemName)」（独立身份 \(gw.id)）"
                                enteredCode = ""
                            case .failure(let err):
                                feedbackIsError = true
                                feedbackMessage = err.localizedDescription
                            }
                        } label: {
                            Text("确认授权此网关")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(enteredCode.count != 6)
                    }
                } else {
                    Section {
                        Button {
                            store.generateEvaluationGatewayJoinRequest(type: .android)
                            feedbackMessage = nil
                        } label: {
                            Label("模拟新「安卓网关」生成 6 位加入码", systemImage: "smartphone")
                        }
                        Button {
                            store.generateEvaluationGatewayJoinRequest(type: .linux)
                            feedbackMessage = nil
                        } label: {
                            Label("模拟新「Linux 网关」生成 6 位加入码", systemImage: "cpu")
                        }
                    } header: {
                        Text("发起测试网关申请（评估用）")
                    } footer: {
                        Text("重新申请会产生新的临时申请，不延长原码；加入码绝不写入普通设置、日志、诊断或持久化明文。")
                    }
                }

                if let msg = feedbackMessage {
                    Section {
                        Label(msg, systemImage: feedbackIsError ? "xmark.octagon.fill" : "checkmark.circle.fill")
                            .foregroundStyle(feedbackIsError ? .red : .green)
                            .font(.footnote)
                    }
                }
            }
            .navigationTitle("网关 6 位码授权")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}
