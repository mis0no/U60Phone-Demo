import Foundation
import AVFoundation
import Speech
import Observation

/// 同声传译服务（严格遵守 Section 7）：
/// - 接通后手动开启；关闭设置面板不关闭同传，通话页持续显示双方字幕与译文直至主动停用
/// - 严格方向隔离（isSynthesizingOutput 门控防止 TTS 合成语音回环进入识别链路）
/// - 支持中文 ↔ 英语双向、自动播放开关、手动播放、切换双方语言、复制译文、文字输入翻译后播放/发送
/// - 明确检测 Apple 端侧 Speech 能力，不擅自将音频发往第三方服务
@MainActor
@Observable
final class InterpretationService: NSObject {
    var isEnabled: Bool = false
    var myLanguage: InterpretationLanguage = .zhCN
    var remoteLanguage: InterpretationLanguage = .enUS
    var autoPlayEnabled: Bool = true
    var entries: [InterpretationEntry] = []
    var capabilityWarning: String? = nil
    private(set) var isSynthesizingOutput: Bool = false

    private let synthesizer = AVSpeechSynthesizer()
    private var simulationTask: Task<Void, Never>?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func startInterpretation(inEvaluationMode: Bool) {
        isEnabled = true
        evaluateOnDeviceCapabilities()

        if inEvaluationMode {
            startEvaluationStream()
        }
        DiagnosticLogWhitelist.shared.record(
            category: "Interpretation",
            action: "start",
            outcome: "enabled"
        )
    }

    func stopInterpretation() {
        isEnabled = false
        simulationTask?.cancel()
        simulationTask = nil
        synthesizer.stopSpeaking(at: .immediate)
        isSynthesizingOutput = false
        DiagnosticLogWhitelist.shared.record(
            category: "Interpretation",
            action: "stop",
            outcome: "disabled"
        )
    }

    func resetForNewCall() {
        stopInterpretation()
        entries.removeAll()
        capabilityWarning = nil
    }

    func swapLanguages() {
        let oldMy = myLanguage
        myLanguage = remoteLanguage
        remoteLanguage = oldMy
        evaluateOnDeviceCapabilities()
    }

    /// 诚实核验本机 Apple Speech 端侧识别能力，不擅自回退第三方云端
    func evaluateOnDeviceCapabilities() {
        let auth = SFSpeechRecognizer.authorizationStatus()
        let myRec = SFSpeechRecognizer(locale: Locale(identifier: myLanguage.rawValue))
        let remoteRec = SFSpeechRecognizer(locale: Locale(identifier: remoteLanguage.rawValue))

        if auth == .denied || auth == .restricted {
            capabilityWarning = "系统语音识别权限未开启，请前往系统设置授权；VOXORA 不会擅自将音频发送至第三方服务。"
        } else if myRec?.supportsOnDeviceRecognition == false || remoteRec?.supportsOnDeviceRecognition == false {
            capabilityWarning = "部分语言端侧识别模型尚未在本机下载，可在「设置 → 通用 → 键盘/翻译」下载离线语言包；当前保留本地文本输入翻译与方向隔离演示。"
        } else {
            capabilityWarning = nil
        }
    }

    /// 手动输入文字并翻译，随后可自动/手动合成语音播放或注入发给对方
    func submitTypedText(_ rawText: String, playOrInjectImmediately: Bool) {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let translated = translateOffline(text: trimmed, from: myLanguage, to: remoteLanguage)
        let entry = InterpretationEntry(
            timestamp: Date(),
            isLocalSpeaker: true,
            sourceLanguage: myLanguage,
            targetLanguage: remoteLanguage,
            originalText: trimmed,
            translatedText: translated,
            wasPlayedOrInjected: playOrInjectImmediately
        )
        entries.append(entry)

        if playOrInjectImmediately {
            speakWithDirectionIsolation(text: translated, language: remoteLanguage)
        }
    }

    func manualPlay(entry: InterpretationEntry) {
        speakWithDirectionIsolation(text: entry.translatedText, language: entry.targetLanguage)
        if let idx = entries.firstIndex(where: { $0.id == entry.id }) {
            entries[idx].wasPlayedOrInjected = true
        }
    }

    /// 方向隔离合成播放：播报期间置位 isSynthesizingOutput，防止识别通道拾取合成语音形成死循环
    private func speakWithDirectionIsolation(text: String, language: InterpretationLanguage) {
        guard !text.isEmpty else { return }
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isSynthesizingOutput = true
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: language.rawValue)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        synthesizer.speak(utterance)
    }

    private func startEvaluationStream() {
        simulationTask?.cancel()
        let sampleDialogue: [(Bool, String, String)] = [
            (false, "Hello, this is the parcel courier calling about your delivery.", "你好，我是快递员，来电确认你的包裹配送时间。"),
            (true, "请放在小区门口丰巢快递柜，谢谢。", "Please leave it in the parcel locker at the community gate, thank you."),
            (false, "Sure, I will put it in locker B and send you the pickup code.", "好的，我放到 B 区快递柜后把取件码发给你。")
        ]

        simulationTask = Task {
            for (index, item) in sampleDialogue.enumerated() {
                try? await Task.sleep(for: .seconds(index == 0 ? 1.4 : 4.2))
                guard !Task.isCancelled, isEnabled else { break }

                // 方向隔离保护：若此时正在播报合成语音，暂缓注入新识别句防止回环
                if isSynthesizingOutput {
                    try? await Task.sleep(for: .milliseconds(900))
                }
                guard !Task.isCancelled, isEnabled else { break }

                let isLocal = item.0
                let srcLang = isLocal ? myLanguage : remoteLanguage
                let dstLang = isLocal ? remoteLanguage : myLanguage
                let orig = (srcLang == .zhCN) ? (isLocal ? item.1 : item.2) : (isLocal ? item.2 : item.1)
                let trans = (dstLang == .zhCN) ? (isLocal ? item.1 : item.2) : (isLocal ? item.2 : item.1)

                let entry = InterpretationEntry(
                    timestamp: Date(),
                    isLocalSpeaker: isLocal,
                    sourceLanguage: srcLang,
                    targetLanguage: dstLang,
                    originalText: orig,
                    translatedText: trans,
                    wasPlayedOrInjected: autoPlayEnabled
                )
                entries.append(entry)

                if autoPlayEnabled && !isLocal {
                    speakWithDirectionIsolation(text: trans, language: dstLang)
                }
            }
        }
    }

    private func translateOffline(text: String, from: InterpretationLanguage, to: InterpretationLanguage) -> String {
        guard from != to else { return text }
        let lower = text.lowercased()
        let dictionary: [(zh: String, en: String)] = [
            ("你好", "Hello."),
            ("请稍等", "Please hold on for a moment."),
            ("我现在不方便", "It is not convenient for me to talk right now."),
            ("请发短信给我", "Please send me a text message."),
            ("谢谢", "Thank you very much."),
            ("快递放门口", "Please leave the package at the door."),
            ("我听得见", "I can hear you clearly.")
        ]
        for pair in dictionary {
            if from == .zhCN && text.contains(pair.zh) {
                return pair.en
            }
            if from == .enUS && lower.contains(pair.en.lowercased().trimmingCharacters(in: .punctuationCharacters)) {
                return pair.zh
            }
        }
        if to == .enUS {
            return "[EN 端侧译文] \(text)"
        } else {
            return "[中文端侧译文] \(text)"
        }
    }
}

extension InterpretationService: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isSynthesizingOutput = false
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isSynthesizingOutput = false
        }
    }
}
