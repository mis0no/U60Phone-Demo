# U60Phone · 云端电话 (iOS 27 Liquid Glass Demo)

面向 **港版中兴 U60 Pro (MU5250) + 国内联通卡 + 香港阿里云中继 + 海外 3HK 手机** 场景打造的 iOS 27 原生风格 Demo 客户端。

## 设计与功能亮点

- **严格还原 iOS 27 系统级布局与液态玻璃 (Liquid Glass)**
  - 采用 iOS 26/27 原生 `TabView` + `.tabBarMinimizeBehavior(.onScrollDown)` + 独立右下角悬浮圆形 `Tab(role: .search)` 搜索按钮。
  - 全量图标采用 **SF Symbols**，所有浮动控制按钮、拨号键盘、通话控制矩阵、信息输入栏与顶部状态胶囊均采用官方 `GlassEffectContainer` / `.glassEffect(.regular.interactive(), in: ...)` / `.buttonStyle(.glass)` API。
- **原生「电话」体验**
  - 支持 iOS 27 电话「统一布局」（顶部个人收藏横滑栏 + 最近通话列表）与「经典列表」一键切换。
  - **模拟联通 VoLTE 全屏来电**与**全屏通话中界面**（支持实时计秒、通话中 DTMF 键盘、自动录音、端侧 AI 实时字幕转写，挂断后自动写入通话记录）。
  - **通话详情页**内置交互式录音波形播放器、倍速切换、端侧 AI 摘要与完整转写文稿复制。
- **原生「信息」体验**
  - 顶部 3 列置顶对话网格 + **验证码自动识别液态玻璃快捷条**（一键复制震动反馈）+ 未读蓝点与滑动置顶/静音/删除手势。
  - 对话页严格还原 iOS 带弯尾绿/灰气泡、验证码气泡下方快捷复制药丸与底部液态玻璃输入栏（给 `10010` 或联系人发消息可体验模拟联通短信自动回复）。
- **U60 Pro 网关面板（参考 `open-u60-pro` / `openu60`）**
  - 展示家中联通 5G SA 信号（n78 / RSRP / SINR / IMS VoLTE）、香港阿里云中继延迟拓扑、7×24 防鼓包直供电充电上限控制（65% 家中常驻 / 100% 出门满电），并内置一键触发测试来电与测试验证码短信。

---

## 在 Windows 上通过 GitHub Actions (Xcode 27) 打包并用 SideStore 安装

本工程使用 **XcodeGen** (`project.yml`) + **GitHub Actions `runs-on: xcode-27`** 自动构建，无需 Mac 即可输出可直接导入 **SideStore / AltStore** 的无签名 `.ipa`（已移除所有会阻止免费账号签名的受限 Entitlements）。

### 第一步：推送代码到 GitHub

1. 在 GitHub 上新建一个仓库（公开或私有均可，例如 `U60Phone-Demo`）。
2. 将本目录（`U60Phone`）内全部文件（**务必包含隐藏目录 `.github/workflows/build-ipa.yml`**）上传/推送到仓库的 `main` 分支：
   - 如果已安装 Git，可在目录内执行：
     ```bash
     git init -b main
     git add .
     git commit -m "Initial iOS 27 Liquid Glass U60Phone Demo"
     git remote add origin https://github.com/<你的用户名>/<你的仓库名>.git
     git push -u origin main
     ```
   - 或者使用 **GitHub Desktop** 将该文件夹添加并 Publish 到 GitHub。

### 第二步：等待 GitHub Actions 用 Xcode 27 自动构建

1. 打开你的 GitHub 仓库 → 点击顶部 **Actions** 标签页。
2. 你会看到 **Build iOS 27 Unsigned IPA (Xcode 27)** 工作流正在运行（也可手动点 **Run workflow**，勾选 `create_release` 可直接生成带下载链接的 Release）。
3. 约 2–4 分钟构建完成后，点击本次运行记录，在底部 **Artifacts** 区域下载 `U60Phone-iOS27-unsigned-ipa.zip`，解压得到 `U60Phone-iOS27-unsigned.ipa`。

### 第三步：用 SideStore 签名安装到 iPhone

1. 将 `U60Phone-iOS27-unsigned.ipa` 传到你的 iPhone（AirDrop / iCloud 云盘 / Telegram / 直接在手机 Safari 打开 GitHub Release 下载）。
2. 打开手机上的 **SideStore**（确保已连接 WireGuard / StosVPN 本地回环）→ 点击左上角 `+` → 选择 `U60Phone-iOS27-unsigned.ipa`。
3. 等待签名安装完成，桌面出现 **「云端电话」** 图标即可直接打开体验（建议 iOS 26.0 / iOS 27.0 及以上系统体验完整液态玻璃效果）。

---

## 后续接入真机与服务端说明

当前版本为纯前端交互 Demo（零外部依赖，无受限权限，确保 SideStore 100% 顺利直签）。待你入手港版 U60 Pro 并开通香港阿里云与 Apple 开发者账号后，可将 `Sources/Store/AppStore.swift` 中的模拟调用替换为：
- **REST / WebSocket 客户端**：对接 U60 Pro 端 `zte-agent` 与香港阿里云 `openu60-relay`；
- **CallKit + PushKit + APNs**：使用 Apple Developer `.p8` 密钥接收后台 VoIP 来电唤醒与短信推送；
- **Opus + AVAudioEngine**：桥接 U60 Pro 8kHz G.711 DSP 语音流并接入端侧 `Speech` 转写。
