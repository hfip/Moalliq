import AVFoundation
import Foundation
import Translation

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

    @Published var isTranslating = false
    @Published var translatedCount = 0
    @Published var translationError: String?

    var onDuck: ((Float) -> Void)?

    private let synthesizer = AVSpeechSynthesizer()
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
        suppressRestore = true
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = makeUtterance(
            text: "أهلاً بك في صوتنا. هذا صوت الدبلجة العربية لفيلمك.",
            rate: Float(speechRate)
        )
        speakingCueId = nil
        synthesizer.speak(utterance)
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
        if synthesizer.isSpeaking {
            suppressRestore = true
            synthesizer.stopSpeaking(at: .immediate)
        }
        onDuck?(Float(duckLevel))
        speakingCueId = cue.id
        let utterance = makeUtterance(text: text, rate: fittedRate(text: text, cueDuration: cue.duration))
        synthesizer.speak(utterance)
    }

    private func stopSpeech() {
        if synthesizer.isSpeaking {
            suppressRestore = true
            synthesizer.stopSpeaking(at: .immediate)
        }
        speakingCueId = nil
        onDuck?(1.0)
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

    private func makeUtterance(text: String, rate: Float) -> AVSpeechUtterance {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "ar-SA")
            ?? AVSpeechSynthesisVoice.speechVoices().first { $0.language.hasPrefix("ar") }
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
