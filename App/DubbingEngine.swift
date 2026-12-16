import AVFoundation
import CryptoKit
import Foundation
import Translation

enum VoiceEngine: String, CaseIterable, Identifiable {
    case piper
    case system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .piper: return "Piper على الجهاز"
        case .system: return "صوت النظام"
        }
    }
}

@MainActor
final class DubbingEngine: NSObject, ObservableObject {
    @Published var cues: [SubtitleCue] = []
    @Published var subtitleName: String = ""
    @Published var language: SubtitleLanguage = .english
    @Published var currentCue: SubtitleCue?

    @Published var dubbingEnabled = true
    @Published var duckLevel: Double = 0.15
    @Published var speechRate: Double = Double(AVSpeechUtteranceDefaultSpeechRate)
    @Published var pitch: Double = 1.0

    @Published var voiceEngine: VoiceEngine = .piper
    @Published var isGeneratingVoice = false
    @Published var generatedCount = 0
    @Published var generationTotal = 0
    @Published var voiceError: String?

    @Published var isTranslating = false
    @Published var translatedCount = 0
    @Published var translationError: String?

    var onDuck: ((Float) -> Void)?

    private let synthesizer = AVSpeechSynthesizer()
    private let piper = PiperVoice()
    private var audioPlayer: AVAudioPlayer?
    private var cancelGenerationRequested = false
    private var lastSpokenCueId: Int?
    private var speakingCueId: Int?
    private var suppressRestore = false
    private var cancelTranslationRequested = false

    override init() {
        super.init()
        synthesizer.delegate = self
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [.duckOthers])
        try? session.setActive(true)
    }

    var translatedTotal: Int { cues.count }

    var piperModelAvailable: Bool { PiperVoice.isModelBundled }

    /// Cues that currently have Arabic text ready to speak.
    var speakableCues: [SubtitleCue] {
        cues.filter { cue in
            guard let text = speakableText(for: cue) else { return false }
            return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    var currentDisplayText: String? {
        guard let cue = currentCue else { return nil }
        return speakableText(for: cue) ?? cue.text
    }

    func setCues(_ newCues: [SubtitleCue], name: String) {
        stopSpeech()
        cues = newCues
        subtitleName = name
        currentCue = nil
        lastSpokenCueId = nil
        translatedCount = newCues.filter { $0.translatedText != nil }.count
        translationError = nil
        voiceError = nil
        refreshGeneratedCount()
    }

    // MARK: - Translation (Apple Translation, on device)

    func translateAll(using session: TranslationSession) async {
        guard language == .english, !cues.isEmpty, !isTranslating else { return }
        isTranslating = true
        cancelTranslationRequested = false
        translationError = nil
        translatedCount = cues.filter { $0.translatedText != nil }.count

        do {
            try await session.prepareTranslation()
        } catch {
            translationError = "حزمة الترجمة من الإنجليزية إلى العربية غير جاهزة على الجهاز. وافق على تنزيلها عند ظهور الطلب، أو من الإعدادات > عام > الترجمة، ثم حاول مرة أخرى."
            isTranslating = false
            return
        }

        for index in cues.indices {
            if cancelTranslationRequested { break }
            if cues[index].translatedText != nil { continue }
            do {
                let response = try await session.translate(cues[index].text)
                cues[index].translatedText = response.targetText
                translatedCount += 1
                if currentCue?.id == cues[index].id {
                    currentCue = cues[index]
                }
            } catch {
                translationError = "توقفت الترجمة عند السطر \(index + 1). تأكد أن حزمة اللغة العربية منزّلة على الجهاز ثم اضغط «ترجم الأسطر» مرة أخرى، وسيكمل من حيث توقف."
                break
            }
        }
        isTranslating = false
        refreshGeneratedCount()
    }

    func cancelTranslation() {
        cancelTranslationRequested = true
    }

    // MARK: - Sync and speech

    func handleTime(_ time: Double, isPlaying: Bool) {
        let cue = cues.first { time >= $0.start && time < $0.end }
        currentCue = cue

        guard isPlaying, dubbingEnabled, let cue else { return }
        guard lastSpokenCueId != cue.id else { return }
        guard let text = speakableText(for: cue), !text.isEmpty else { return }

        lastSpokenCueId = cue.id
        speak(text, cue: cue)
    }

    func pauseDubbing() {
        stopSpeech()
    }

    func resetSync() {
        lastSpokenCueId = nil
        stopSpeech()
    }

    func speakTest() {
        let text = "أهلاً بك في صوتنا. هذا صوت الدبلجة العربية لفيلمك."
        stopSpeech()
        if voiceEngine == .piper {
            let destination = cacheURL(text: text, speed: piperSpeed(text: text, cueDuration: 4))
            Task {
                let ready = FileManager.default.fileExists(atPath: destination.path)
                    || await piper.generate(text: text, speed: piperSpeed(text: text, cueDuration: 4), to: destination)
                if ready {
                    playPiperFile(destination, cueId: nil, duck: false)
                } else {
                    voiceError = "تعذّر توليد صوت Piper. تأكد أن النموذج مضمّن في التطبيق، أو جرّب صوت النظام."
                    speakWithSystem(text, rate: Float(speechRate), cueId: nil, duck: false)
                }
            }
        } else {
            speakWithSystem(text, rate: Float(speechRate), cueId: nil, duck: false)
        }
    }

    private func speakableText(for cue: SubtitleCue) -> String? {
        switch language {
        case .arabic:
            return cue.text
        case .english:
            return cue.translatedText
        }
    }

    private func speak(_ text: String, cue: SubtitleCue) {
        stopCurrentVoice()
        if voiceEngine == .piper {
            let file = cacheURL(text: text, speed: piperSpeed(text: text, cueDuration: cue.duration))
            if FileManager.default.fileExists(atPath: file.path),
               playPiperFile(file, cueId: cue.id, duck: true) {
                return
            }
            // Not generated yet (or playback failed): fall back to the
            // system voice so the line is never silently dropped.
        }
        speakWithSystem(text, rate: fittedRate(text: text, cueDuration: cue.duration),
                        cueId: cue.id, duck: true)
    }

    private func speakWithSystem(_ text: String, rate: Float, cueId: Int?, duck: Bool) {
        if duck { onDuck?(Float(duckLevel)) }
        speakingCueId = cueId
        synthesizer.speak(makeUtterance(text: text, rate: rate))
    }

    @discardableResult
    private func playPiperFile(_ file: URL, cueId: Int?, duck: Bool) -> Bool {
        do {
            let player = try AVAudioPlayer(contentsOf: file)
            player.delegate = self
            player.volume = 1.0
            player.prepareToPlay()
            guard player.play() else { return false }
            audioPlayer = player
            if duck { onDuck?(Float(duckLevel)) }
            speakingCueId = cueId
            return true
        } catch {
            return false
        }
    }

    private func stopCurrentVoice() {
        if synthesizer.isSpeaking {
            suppressRestore = true
            synthesizer.stopSpeaking(at: .immediate)
        }
        if let audioPlayer, audioPlayer.isPlaying {
            audioPlayer.stop()
        }
        audioPlayer = nil
    }

    private func stopSpeech() {
        stopCurrentVoice()
        speakingCueId = nil
        onDuck?(1.0)
    }

    // MARK: - Piper pre-generation and cache

    private var voiceCacheDirectory: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return caches.appendingPathComponent("SawtnaVoice", isDirectory: true)
    }

    /// Cache file for a line; the key includes the line text (and the
    /// generation speed), so identical lines are never generated twice.
    private func cacheURL(text: String, speed: Float) -> URL {
        let key = "\(text)|\(String(format: "%.2f", speed))"
        let digest = SHA256.hash(data: Data(key.utf8))
        let name = digest.map { String(format: "%02x", $0) }.joined()
        return voiceCacheDirectory.appendingPathComponent("\(name).wav")
    }

    /// Piper generation speed fitted to the cue duration (0.8–1.6).
    private func piperSpeed(text: String, cueDuration: Double) -> Float {
        // Rough estimate: about 13 Arabic characters per second at speed 1.
        let estimatedSeconds = Double(text.count) / 13.0
        let userFactor = speechRate / 0.5
        let desired = max(1.0, estimatedSeconds / cueDuration) * userFactor
        return Float(min(max(desired, 0.8), 1.6))
    }

    func refreshGeneratedCount() {
        let ready = speakableCues.filter { cue in
            guard let text = speakableText(for: cue) else { return false }
            let file = cacheURL(text: text, speed: piperSpeed(text: text, cueDuration: cue.duration))
            return FileManager.default.fileExists(atPath: file.path)
        }
        generatedCount = ready.count
        generationTotal = speakableCues.count
    }

    /// Pre-generates Piper audio for every speakable cue, skipping lines
    /// already in the cache. Cancellable and resumable.
    func generateAllVoice() async {
        guard !isGeneratingVoice else { return }
        guard piperModelAvailable else {
            voiceError = "نموذج Piper غير موجود داخل التطبيق. أعد تثبيت نسخة مبنية مع النموذج، أو استخدم صوت النظام."
            return
        }
        let pending = speakableCues
        guard !pending.isEmpty else {
            voiceError = "لا توجد أسطر عربية جاهزة بعد. ترجم الأسطر أولاً أو اختر ملف ترجمة عربياً."
            return
        }
        isGeneratingVoice = true
        cancelGenerationRequested = false
        voiceError = nil
        generationTotal = pending.count
        generatedCount = 0

        for cue in pending {
            if cancelGenerationRequested { break }
            guard let text = speakableText(for: cue) else { continue }
            let speed = piperSpeed(text: text, cueDuration: cue.duration)
            let file = cacheURL(text: text, speed: speed)
            if FileManager.default.fileExists(atPath: file.path) {
                generatedCount += 1
                continue
            }
            let ok = await piper.generate(text: text, speed: speed, to: file)
            if ok {
                generatedCount += 1
            } else {
                voiceError = "توقف توليد الصوت عند سطر. اضغط «توليد الصوت العربي» مرة أخرى وسيكمل من حيث توقف، والأسطر غير المولّدة ستُنطق بصوت النظام."
                break
            }
        }
        isGeneratingVoice = false
    }

    func cancelVoiceGeneration() {
        cancelGenerationRequested = true
    }

    private func fittedRate(text: String, cueDuration: Double) -> Float {
        let base = speechRate
        // Rough estimate: about 13 Arabic characters per second at rate 0.5.
        let estimatedSeconds = Double(text.count) / 13.0 * (0.5 / base)
        var rate = base
        if estimatedSeconds > cueDuration {
            rate = base * estimatedSeconds / cueDuration
        }
        return Float(min(max(rate, 0.35), 0.72))
    }

    /// Best downloaded Arabic system voice: premium, then enhanced, then
    /// the compact default; Saudi Arabic preferred within the same tier.
    private static func bestArabicVoice() -> AVSpeechSynthesisVoice? {
        let arabic = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("ar") }
        return arabic.sorted { lhs, rhs in
            if lhs.quality.rawValue != rhs.quality.rawValue {
                return lhs.quality.rawValue > rhs.quality.rawValue
            }
            return lhs.language == "ar-SA" && rhs.language != "ar-SA"
        }.first ?? AVSpeechSynthesisVoice(language: "ar-SA")
    }

    private func makeUtterance(text: String, rate: Float) -> AVSpeechUtterance {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Self.bestArabicVoice()
        utterance.rate = rate
        utterance.pitchMultiplier = Float(pitch)
        utterance.volume = 1.0
        return utterance
    }
}

extension DubbingEngine: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                       didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.speechEnded()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                       didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.speechEnded()
        }
    }

    private func speechEnded() {
        if suppressRestore {
            suppressRestore = false
            return
        }
        speakingCueId = nil
        onDuck?(1.0)
    }
}


extension DubbingEngine: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.audioPlayer = nil
            self.speechEnded()
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        Task { @MainActor in
            self.audioPlayer = nil
            self.speechEnded()
        }
    }
}
