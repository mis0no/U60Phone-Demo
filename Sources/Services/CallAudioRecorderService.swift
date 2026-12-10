import Foundation
import AVFoundation
import Observation
import Speech

/// 真实端侧通话录音（AVAudioRecorder -> .m4a）、真实音频回放（AVAudioPlayer）与端侧离线语音转写（SFSpeechRecognizer）
@MainActor
final class CallAudioRecorderService: NSObject {
    static let shared = CallAudioRecorderService()

    private var recorder: AVAudioRecorder?
    private var currentFileURL: URL?
    private var recordingStartedAt: Date?

    private override init() {
        super.init()
    }

    var isRecording: Bool {
        recorder?.isRecording == true
    }

    static var recordingsDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = docs.appendingPathComponent("CallRecordings", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func fileURL(for fileName: String) -> URL {
        recordingsDirectory.appendingPathComponent(fileName)
    }

    /// 请求真实麦克风权限并开始录制 .m4a 音频
    func startRecording(callID: UUID) async -> Bool {
        let granted: Bool
        switch AVAudioApplication.shared.recordPermission {
        case .granted:
            granted = true
        case .undetermined:
            granted = await AVAudioApplication.requestRecordPermission()
        case .denied:
            granted = false
        @unknown default:
            granted = false
        }
        guard granted else { return false }

        let fileName = "call_\(callID.uuidString).m4a"
        let url = Self.fileURL(for: fileName)

        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 16000.0,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]

        do {
            let audioRecorder = try AVAudioRecorder(url: url, settings: settings)
            audioRecorder.isMeteringEnabled = true
            audioRecorder.prepareToRecord()
            guard audioRecorder.record() else { return false }
            recorder = audioRecorder
            currentFileURL = url
            recordingStartedAt = Date()
            return true
        } catch {
            return false
        }
    }

    /// 结束当前录音并返回本地文件名与时长
    func stopRecording() -> (fileName: String, url: URL, duration: Int)? {
        guard let activeRecorder = recorder, let url = currentFileURL else { return nil }
        let elapsed = max(1, Int(activeRecorder.currentTime > 0.5 ? activeRecorder.currentTime : Date().timeIntervalSince(recordingStartedAt ?? Date())))
        activeRecorder.stop()
        recorder = nil
        currentFileURL = nil
        recordingStartedAt = nil
        return (url.lastPathComponent, url, elapsed)
    }

    /// 使用苹果原生 SFSpeechRecognizer 对录制的 .m4a 文件进行真实端侧转文字
    func transcribeAudioFile(at url: URL) async -> String? {
        let auth = await requestSpeechAuthorization()
        guard auth == .authorized else { return nil }

        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN")) ?? SFSpeechRecognizer(),
              recognizer.isAvailable else {
            return nil
        }

        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        return await withCheckedContinuation { continuation in
            var resumed = false
            recognizer.recognitionTask(with: request) { result, error in
                guard !resumed else { return }
                if let result, result.isFinal {
                    resumed = true
                    let text = result.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
                    continuation.resume(returning: text.isEmpty ? nil : text)
                } else if error != nil {
                    resumed = true
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        let current = SFSpeechRecognizer.authorizationStatus()
        if current != .notDetermined {
            return current
        }
        return await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }
}

/// 真实端侧实时麦克风语音转写引擎（AVAudioEngine + SFSpeechAudioBufferRecognitionRequest）
@MainActor
final class LiveSpeechTranscriber {
    static let shared = LiveSpeechTranscriber()

    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private(set) var isRunning = false

    private init() {}

    func start(
        onPartialOrFinal: @escaping @MainActor (String) -> Void,
        onError: @escaping @MainActor (String) -> Void
    ) async {
        stop()

        let micGranted: Bool
        switch AVAudioApplication.shared.recordPermission {
        case .granted: micGranted = true
        case .undetermined: micGranted = await AVAudioApplication.requestRecordPermission()
        default: micGranted = false
        }
        guard micGranted else {
            onError("请在系统设置中允许访问麦克风以启用实时转写")
            return
        }

        let speechStatus = await CallAudioRecorderService.shared.requestSpeechAuthorization()
        guard speechStatus == .authorized else {
            onError("请在系统设置中允许语音识别以启用实时转写")
            return
        }

        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN")) ?? SFSpeechRecognizer(),
              recognizer.isAvailable else {
            onError("当前设备端侧语音识别暂不可用")
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }
        recognitionRequest = request

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0 else {
            onError("未能获取麦克风音频输入格式")
            return
        }

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak request] buffer, _ in
            request?.append(buffer)
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
            isRunning = true
        } catch {
            stop()
            onError("麦克风实时转写引擎启动失败")
            return
        }

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            if let result {
                let text = result.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty {
                    Task { @MainActor in
                        onPartialOrFinal(text)
                    }
                }
            }
            if error != nil {
                Task { @MainActor in
                    self?.stop()
                }
            }
        }
    }

    func stop() {
        isRunning = false
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
    }
}

/// 真实录音文件回放器（基于 AVAudioPlayer，支持 1x / 1.5x / 2x 真实变速播放与实时进度）
@MainActor
@Observable
final class CallAudioPlayerController: NSObject, AVAudioPlayerDelegate {
    var isPlaying: Bool = false
    var progress: Double = 0
    var currentSeconds: Int = 0
    var totalSeconds: Int = 0
    var rate: Double = 1.0

    private var player: AVAudioPlayer?
    private var timerTask: Task<Void, Never>?

    func loadAndToggle(url: URL) -> Bool {
        if isPlaying {
            pause()
            return true
        }

        if player == nil || player?.url != url {
            do {
                let session = AVAudioSession.sharedInstance()
                try? session.setCategory(.playback, mode: .spokenAudio, options: [])
                try? session.setActive(true)
                let newPlayer = try AVAudioPlayer(contentsOf: url)
                newPlayer.delegate = self
                newPlayer.enableRate = true
                newPlayer.rate = Float(rate)
                newPlayer.prepareToPlay()
                player = newPlayer
                totalSeconds = max(1, Int(ceil(newPlayer.duration)))
            } catch {
                return false
            }
        }

        guard let player else { return false }
        if progress >= 0.99 {
            player.currentTime = 0
            progress = 0
            currentSeconds = 0
        }
        player.rate = Float(rate)
        player.play()
        isPlaying = true
        startProgressTimer()
        return true
    }

    func setRate(_ newRate: Double) {
        rate = newRate
        if let player {
            player.rate = Float(newRate)
        }
    }

    func pause() {
        player?.pause()
        isPlaying = false
        timerTask?.cancel()
    }

    func stop() {
        player?.stop()
        player = nil
        isPlaying = false
        timerTask?.cancel()
    }

    private func startProgressTimer() {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self, let player = self.player, self.isPlaying else { break }
                let dur = max(player.duration, 0.1)
                self.currentSeconds = Int(player.currentTime)
                self.totalSeconds = max(1, Int(ceil(dur)))
                self.progress = min(1.0, player.currentTime / dur)
            }
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.isPlaying = false
            self.progress = 1.0
            self.currentSeconds = self.totalSeconds
            self.timerTask?.cancel()
        }
    }
}
