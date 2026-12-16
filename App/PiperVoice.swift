import Foundation
import SherpaOnnx

/// On-device Arabic voice using the Piper model `ar_JO-kareem-low`
/// (single Jordanian voice, 16 kHz) through sherpa-onnx.
///
/// The model files are downloaded at build time into
/// `App/Resources/PiperModel` and bundled as a folder reference, so at
/// runtime they live at `Bundle.main.resourceURL/PiperModel/...`.
///
/// The sherpa-onnx wrapper is not safe for concurrent use, so every call
/// (initialisation and generation) is funnelled through one serial queue.
final class PiperVoice {
    private let queue = DispatchQueue(label: "com.sawtna.piper", qos: .userInitiated)

    // Only ever touched on `queue`.
    private var tts: SherpaOnnxOfflineTtsWrapper?
    private var initialisationFailed = false

    static var modelDirectory: URL? {
        Bundle.main.resourceURL?.appendingPathComponent("PiperModel", isDirectory: true)
    }

    /// Whether the model files are present in the app bundle.
    static var isModelBundled: Bool {
        guard let directory = modelDirectory else { return false }
        let files = [
            directory.appendingPathComponent("ar_JO-kareem-low.onnx"),
            directory.appendingPathComponent("tokens.txt"),
            directory.appendingPathComponent("espeak-ng-data", isDirectory: true)
        ]
        return files.allSatisfy { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// Generates speech for `text` into a WAV file at `destination`.
    /// Runs on the serial background queue; returns true on success.
    func generate(text: String, speed: Float, to destination: URL) async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: self.generateSync(text: text, speed: speed, to: destination))
            }
        }
    }

    // MARK: - Serial queue only

    private func generateSync(text: String, speed: Float, to destination: URL) -> Bool {
        guard let tts = wrapper() else { return false }

        var generationConfig = SherpaOnnxGenerationConfigSwift()
        generationConfig.sid = 0
        generationConfig.speed = speed
        generationConfig.silenceScale = 0.2

        let audio = tts.generateWithConfig(
            text: text,
            config: generationConfig,
            callback: nil,
            arg: nil
        )

        let directory = destination.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: destination)
        return audio.save(filename: destination.path) == 1
    }

    private func wrapper() -> SherpaOnnxOfflineTtsWrapper? {
        if let tts { return tts }
        if initialisationFailed { return nil }
        guard Self.isModelBundled, let directory = Self.modelDirectory else {
            initialisationFailed = true
            return nil
        }

        let vitsConfig = sherpaOnnxOfflineTtsVitsModelConfig(
            model: directory.appendingPathComponent("ar_JO-kareem-low.onnx").path,
            lexicon: "",
            tokens: directory.appendingPathComponent("tokens.txt").path,
            dataDir: directory.appendingPathComponent("espeak-ng-data", isDirectory: true).path
        )
        let modelConfig = sherpaOnnxOfflineTtsModelConfig(vits: vitsConfig)
        var config = sherpaOnnxOfflineTtsConfig(model: modelConfig)
        let wrapper = SherpaOnnxOfflineTtsWrapper(config: &config)
        tts = wrapper
        return wrapper
    }
}
