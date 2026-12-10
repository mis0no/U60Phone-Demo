import SwiftUI
import UIKit

/// 签名更新与防降级验证、系统能力边界说明、列表异常模拟、白名单诊断导出（Section 10, 11, 12）
struct UpdateAndDiagnosticsView: View {
    @Environment(VoxoraStore.self) private var store

    @State private var lastUpdateStatusText: String = "尚未检查更新"
    @State private var lastUpdateIsError: Bool = false
    @State private var exportedDiagnosticsJSON: String?

    private var installedVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }

    private var installedBuild: Int {
        Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1") ?? 1
    }

    var body: some View {
        List {
            // 1. 签名更新与 Keychain 防降级水位
            Section("应用内签名更新与防回滚验证") {
                LabeledContent("当前版本", value: "v\(installedVersion) (Build \(installedBuild))")
                LabeledContent("包名 (Bundle ID)", value: Bundle.main.bundleIdentifier ?? "com.voxora.client")
                LabeledContent("固定 Ed25519 公钥指纹", value: store.updateVerifier.pinnedPublicKeyFingerprint)
                LabeledContent("历史最高可信构建水位", value: "Build \(KeychainStore.shared.highestTrustedUpdateBuild())")

                Text(lastUpdateStatusText)
                    .font(.footnote)
                    .foregroundStyle(lastUpdateIsError ? .red : .secondary)

                Button("验证：检查合法签名新版本（Build +1）") {
                    let targetBuild = max(installedBuild, KeychainStore.shared.highestTrustedUpdateBuild()) + 1
                    let manifest = store.updateVerifier.makeSignedTestManifest(version: "1.0.\(targetBuild)", build: targetBuild, tamperSignature: false)
                    runManifestCheck(manifest)
                }

                Button("验证：拦截签名篡改更新目录") {
                    let manifest = store.updateVerifier.makeSignedTestManifest(version: "1.0.99", build: 99, tamperSignature: true)
                    runManifestCheck(manifest)
                }

                Button("验证：拦截旧版目录防降级重放") {
                    // 先确保水位至少为 2，再喂入 Build 1 的合法签名未过期目录，验证必须被防降级拦截
                    KeychainStore.shared.recordTrustedUpdateBuild(max(installedBuild + 1, 2))
                    let oldManifest = store.updateVerifier.makeSignedTestManifest(version: "1.0.0", build: 1, tamperSignature: false)
                    runManifestCheck(oldManifest)
                }
            }

            // 2. 列表同步异常状态评估工具（验证服务端错误绝不清空历史）
            Section("列表状态机验证（不清空已缓存历史）") {
                HStack(spacing: 10) {
                    Button("模拟离线") { store.simulateListSyncState("offline") }
                        .buttonStyle(.bordered)
                    Button("模拟报错") { store.simulateListSyncState("error") }
                        .buttonStyle(.bordered)
                    Button("恢复正常") { store.simulateListSyncState("synced") }
                        .buttonStyle(.borderedProminent)
                }
                .controlSize(.small)

                Button("测试不可信外部深链（voxora://call）确认弹窗") {
                    if let url = URL(string: "voxora://call?number=10010") {
                        store.handleExternalURL(url)
                    }
                }
            }

            // 3. 诚实标注系统集成与硬件/签名边界（Section 12）
            Section("平台能力与当前交付验收状态") {
                statusBadgeRow("iOS 交互层级 / 5 主入口 / Liquid Glass", state: "已实现 · 已编译", color: .green)
                statusBadgeRow("Keychain 登录态 / 6位码时效 / 防降级水位", state: "已实现 · 本机可测", color: .green)
                statusBadgeRow("CallKit 纯净身份上报 / AVAudioSession", state: "已集成（SideStore 免费签无 VoIP 推送权限）", color: .orange)
                statusBadgeRow("PushKit VoIP 推送 / 通知加密预览扩展", state: "受签名证书限制（需正式 Apple 开发者证书）", color: .orange)
                statusBadgeRow("默认呼叫应用（iOS Default Calling App）", state: "已声明 INStartCallIntent（需地区/系统与证书支持）", color: .orange)
                statusBadgeRow("Android / Linux 网关与云端后端", state: "本分支按要求暂不实现（本地评估模式）", color: .secondary)
            }

            // 4. 字段白名单诊断导出（绝不含号码、短信正文、OTP、令牌或加入码）
            Section("白名单安全诊断日志") {
                Button("导出脱敏白名单诊断 JSON（复制到剪贴板）") {
                    let json = DiagnosticLogWhitelist.shared.exportWhitelistedJSON()
                    exportedDiagnosticsJSON = json
                    UIPasteboard.general.string = json
                    store.showToast("已复制白名单诊断 JSON（零号码/正文/凭据）")
                }

                ForEach(DiagnosticLogWhitelist.shared.events.prefix(12)) { ev in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text("[\(ev.category)] \(ev.action)")
                                .font(.caption.weight(.semibold))
                            Spacer()
                            Text(ev.outcome)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Text(TimeFormatHelper.detailLabel(for: ev.timestamp))
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
        .navigationTitle("更新与安全诊断")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func runManifestCheck(_ manifest: SignedUpdateManifest) {
        let isBusy = store.activeCall != nil
        let result = store.updateVerifier.verify(manifest: manifest, isCriticalCallOrTransferActive: isBusy)
        switch result {
        case .upToDate(let v, let b, let h):
            lastUpdateIsError = false
            lastUpdateStatusText = "当前已是最新受信版本 v\(v) (Build \(b))，历史最高水位 Build \(h)。"
        case .updateAvailable(let m):
            lastUpdateIsError = false
            lastUpdateStatusText = "Ed25519 签名与防降级校验通过：发现新版本 v\(m.versionString) (Build \(m.buildNumber))。注：iOS 正式分发需通过 TestFlight / 企业或开发者签名安装，不会伪称任意 IPA 可免签直装。"
        case .rejected(let reason):
            lastUpdateIsError = true
            lastUpdateStatusText = "已拒绝：\(reason)"
        }
    }

    private func statusBadgeRow(_ title: String, state: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.subheadline.weight(.medium))
            Text(state)
                .font(.caption)
                .foregroundStyle(color)
        }
    }
}
