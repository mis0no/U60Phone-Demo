import SwiftUI

struct DeviceDashboardSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var isTestingLatency = false

    var body: some View {
        @Bindable var bindableStore = store

        NavigationStack {
            List {
                // 设备与链路总览
                Section {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 12) {
                            Image(systemName: "wifi.router.fill")
                                .font(.system(size: 28, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 54, height: 54)
                                .background(
                                    LinearGradient(colors: [.blue, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                )

                            VStack(alignment: .leading, spacing: 3) {
                                Text(store.gateway.modelName)
                                    .font(.headline)
                                Text(store.gateway.firmwareVersion)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                HStack(spacing: 6) {
                                    Circle().fill(Color.green).frame(width: 7, height: 7)
                                    Text("IMS VoLTE 已注册 · 遥测已拦截 \(store.gateway.telemetryBlockedCount) 次")
                                        .font(.caption2)
                                        .foregroundStyle(.green)
                                }
                            }
                        }

                        // 链路可视化
                        HStack(spacing: 8) {
                            topologyNode(title: "家中联通", subtitle: "5G \(store.gateway.networkBand)", symbol: "antenna.radiowaves.left.and.right")
                            Image(systemName: "arrow.left.arrow.right")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            topologyNode(title: "香港阿里云", subtitle: "\(store.gateway.relayLatencyMs)ms BGP", symbol: "server.rack")
                            Image(systemName: "arrow.left.arrow.right")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            topologyNode(title: "本机 iPhone", subtitle: "3HK · APNs", symbol: "iphone")
                        }
                    }
                    .padding(.vertical, 6)
                }

                // 蜂窝与语音参数
                Section("基带与语音桥接 (openu60 架构)") {
                    LabeledContent("运营商与号卡", value: "\(store.gateway.carrierName) · \(store.gateway.localNumber)")
                    LabeledContent("信号质量", value: "RSRP \(store.gateway.rsrpDbm) dBm · SINR \(store.gateway.sinrDb) dB")
                    LabeledContent("当前网络上行", value: store.gateway.uplinkMode)
                    LabeledContent("语音编码通道", value: store.gateway.audioCodec)
                    Toggle("自动双向通话录音与端侧转写", isOn: $bindableStore.gateway.autoRecordCalls)
                }

                // 长期插电保护（防鼓包）
                Section("供电与电池健康（家中 7×24 守护）") {
                    LabeledContent("当前电量 / 机身温度", value: "\(store.gateway.batteryPercent)% · \(String(format: "%.1f°C", store.gateway.deviceTempCelsius))")

                    Toggle("直供电充电上限保护（防鼓包）", isOn: $bindableStore.gateway.chargeLimitEnabled)

                    if store.gateway.chargeLimitEnabled {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("停充阈值")
                                Spacer()
                                Text("\(Int(store.gateway.chargeLimitPercent))%")
                                    .monospacedDigit()
                                    .foregroundStyle(.blue)
                                    .fontWeight(.semibold)
                            }
                            Slider(value: $bindableStore.gateway.chargeLimitPercent, in: 50...100, step: 5)
                                .tint(.blue)
                        }

                        HStack(spacing: 10) {
                            Button("家中常驻 (65%)") {
                                Haptics.light()
                                store.gateway.chargeLimitPercent = 65
                                store.gateway.batteryPercent = 65
                                store.showToast("已切换家中常驻保护上限 65%")
                            }
                            .buttonStyle(.glass)

                            Button("出门充满 (100%)") {
                                Haptics.light()
                                store.gateway.chargeLimitPercent = 100
                                store.showToast("已临时解除上限，开始充满电池")
                            }
                            .buttonStyle(.glass)
                        }
                    }
                }

                // Demo 实时体验测试区（真系统 CallKit / 通讯录 / 本地通知集成）
                Section("真系统能力体验测试") {
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            store.simulateIncomingCall()
                        }
                    } label: {
                        Label("触发一次全屏来电（同步 CallKit）", systemImage: "phone.arrow.down.left.fill")
                    }

                    Button {
                        dismiss()
                        store.scheduleDelayedIncomingCall(seconds: 5)
                    } label: {
                        Label("5 秒后触发锁屏 CallKit 来电（可锁屏体验壁纸模糊）", systemImage: "lock.iphone")
                    }

                    Button {
                        store.simulateIncomingOTPSMS()
                    } label: {
                        Label("触发模拟验证码短信（含真实 iOS 通知横幅）", systemImage: "message.badge.filled.fill")
                    }

                    Button {
                        Task { await store.syncSystemContacts(showFeedback: true) }
                    } label: {
                        Label(
                            store.hasLoadedSystemContacts ? "重新同步系统通讯录（已连接）" : "授权并读取系统通讯录",
                            systemImage: "person.crop.circle.badge.checkmark"
                        )
                    }

                    Button {
                        testLatency()
                    } label: {
                        HStack {
                            Label("重测香港阿里云中继延迟", systemImage: "speedometer")
                            Spacer()
                            if isTestingLatency {
                                ProgressView()
                            } else {
                                Text("\(store.gateway.relayLatencyMs) ms")
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .navigationTitle("U60 Pro 网关")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private func topologyNode(title: String, subtitle: String, symbol: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.blue)
            Text(title)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
            Text(subtitle)
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func testLatency() {
        isTestingLatency = true
        Haptics.light()
        Task {
            try? await Task.sleep(for: .milliseconds(650))
            store.gateway.relayLatencyMs = Int.random(in: 31...44)
            isTestingLatency = false
            Haptics.success()
        }
    }
}
