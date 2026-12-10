# VOXORA iOS 客户端（`voxora-ios` 分支）

本分支依据 **VOXORA 四端通信系统规范** 从零独立实现 **iOS 客户端**，采用独立包名 `com.voxora.client` 与独立原创圆角透明底图标，可与 `main` 分支的 `U60Phone (com.u60phone.demo)` 同机并存对比评估。

## 架构与核心模块

- **Contracts (`Sources/Contracts/`)**
  - `VoxoraModels.swift`: 强绑定通话身份 `CallIdentity`、通话状态机 `CallLifecyclePhase`、独立线路绑定 `DefaultLineBinding`、列表同步状态 `ListSyncState`、短信投递状态机、双声道本地录音与语音信箱模型。
  - `KeychainStore.swift`: 系统 Keychain 凭据存储 + 退出登录不重置的防降级最高可信更新水位 (`highestTrustedUpdateBuild`)。
  - `SecurityServices.swift`: `CryptoKit` Ed25519 签名更新验证器与防回滚校验、HKDF-SHA256 方向隔离 + ChaCha20-Poly1305 20ms PCM 媒体向量自检、6 位一次性 5 分钟网关加入码状态机、幂等账本 `IdempotencyLedger`、白名单安全日志 `DiagnosticLogWhitelist`。
  - `CallKitBridge.swift`: `CXProvider` + `CXCallController` + `AVAudioSession` 生命周期桥接（系统来电与最近通话仅传入纯姓名/号码，零归属地与网关污染）。
- **Services (`Sources/Services/`)**
  - `AudioRecordingService.swift`: 账号隔离的本地双声道 PCM WAV 录音存储、可用磁盘空间校验、中断安全收尾及共用音频播放器。
  - `InterpretationService.swift`: 同声传译引擎（中文 ⇄ 英语、方向隔离防止 TTS 语音回环识别、自动/手动播放、文字输入翻译、收起面板后通话页字幕持续可见）。
  - `VoicemailService.swift`: 本地缓存留言 SHA-256 完整性校验与 Apple 端侧 `SFSpeechRecognizer` 离线语音转文字。
  - `SystemContactsService.swift`: 系统 `CNContactStore` 非阻塞读取与原生新建联系人页。
- **Store & Views (`Sources/Store/`, `Sources/Views/`)**
  - 5 个主入口：**通话 / 联系人 / 拨号键盘 / 消息 / 我的**。
  - 严格覆盖最近通话原线路回拨、按 `(号码, SIM)` 水位隔离删除、长短信分段计数、网关 6 位码 5 分钟实时倒计时过期拦截、不可信外部深链确认弹窗、以及浅色/深色/跟随系统主题。

## 诚实验收状态（Section 12）

| 能力项 | 状态 |
| --- | --- |
| iOS 5 主入口层级、Liquid Glass、深浅色与大字号 | 已实现 · 已编译 |
| Keychain 登录态、角色权限矩阵、退出前撤销校验 | 已实现 · 本机可测 |
| 6 位一次性网关加入码（5 分钟严格失效/防重放/不写日志） | 已实现 · 本机可测 |
| 独立默认拨号卡/默认短信卡持久化、最近通话严格原线路回拨 | 已实现 · 本机可测 |
| 统一通话页（34pt 名称/20pt 归属地/22pt 接通后计时）、DTMF、质量诊断 | 已实现 · 本机可测 |
| 手动双声道本机通话录音（告知提醒、回放、分享、删除） | 已实现 · 本机可测 |
| 同声传译（双向、自动/手动播放、文字翻译、关闭面板持续字幕） | 已实现 · 本机可测 |
| 语音信箱缓存增量同步、SHA-256 校验、Apple 端侧语音转文字 | 已实现 · 本机可测 |
| Ed25519 签名更新验证 + Keychain 防降级水位 | 已实现 · 本机可测 |
| CallKit / PushKit VoIP 推送 / 通知加密预览扩展 / 默认呼叫应用 | 已集成协议与声明 · 受 SideStore 无 VoIP 证书签名限制 |
| Android 网关 / Linux 网关 / 云端后端 | 本分支按需求暂未实现（使用离线评估沙盒验证 iOS 端） |
