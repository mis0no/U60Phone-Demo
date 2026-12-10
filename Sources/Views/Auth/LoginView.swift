import SwiftUI

struct LoginView: View {
    @Environment(VoxoraStore.self) private var store

    @State private var serverEndpoint: String = "https://cloud.voxora.internal"
    @State private var email: String = ""
    @State private var password: String = ""
    @State private var totpCode: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 10) {
                        Image(systemName: "waveform.circle.fill")
                            .font(.system(size: 56))
                            .foregroundStyle(.tint)
                        Text("VOXORA")
                            .font(.largeTitle.weight(.bold))
                        Text("个人自用远程电话与短信客户端 · 受控账号登录")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
                .listRowBackground(Color.clear)

                Section("受控服务端与凭据") {
                    TextField("云端服务地址（HTTPS）", text: $serverEndpoint)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)

                    TextField("账号邮箱", text: $email)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.emailAddress)

                    SecureField("密码", text: $password)

                    TextField("验证器 6 位动态验证码（TOTP）", text: $totpCode)
                        .keyboardType(.numberPad)
                }

                if let error = store.authErrorBanner {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                            .font(.footnote)
                    }
                }

                Section {
                    Button {
                        _ = store.signIn(
                            email: email,
                            password: password,
                            totpCode: totpCode,
                            serverEndpoint: serverEndpoint,
                            isEvaluationSandbox: false
                        )
                    } label: {
                        Text("验证并登录")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                } footer: {
                    Text("不提供公开注册。登录会话将安全写入 iOS 系统 Keychain，并按账号/成员角色实施服务端授权隔离。")
                }

                Section {
                    Button {
                        _ = store.signIn(
                            email: "owner@voxora.local",
                            password: "eval-local-session",
                            totpCode: String(Int.random(in: 100000...999999)),
                            serverEndpoint: "local://evaluation-sandbox",
                            isEvaluationSandbox: true
                        )
                    } label: {
                        Label("一键进入本地评估会话（无需云端服务器）", systemImage: "play.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                } header: {
                    Text("离线架构与体验评估")
                } footer: {
                    Text("用于无云端部署时完整评估 VOXORA iOS 交互层级、通话状态机、双声道本机录音、同声传译、语音信箱、6 位配对码时效与签名更新防降级机制。进入后可随时在「我的 → 账号与会话」测试真实退出登录与重新认证。")
                }
            }
            .navigationTitle("登录 VOXORA")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
