import AVFoundation
import Foundation

@MainActor
final class PlayerEngine: ObservableObject {
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var userIntentPlaying = false
    @Published var playbackRate: Float = 1.0
    @Published var hasVideo = false
    @Published var videoName: String = ""

    let player = AVPlayer()
    var onTime: ((Double) -> Void)?

    private var timeObserver: Any?

    init() {
        player.automaticallyWaitsToMinimizeStalling = true
        let interval = CMTime(seconds: 0.1, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self else { return }
            Task { @MainActor in
                self.tick(time.seconds)
            }
        }
    }

    private func tick(_ seconds: Double) {
        guard seconds.isFinite else { return }
        currentTime = seconds
        if let itemDuration = player.currentItem?.duration.seconds,
           itemDuration.isFinite, itemDuration > 0 {
            duration = itemDuration
        }
        if duration > 0, seconds >= duration - 0.25, userIntentPlaying {
            userIntentPlaying = false
        }
        onTime?(seconds)
    }

    func load(url: URL, name: String) {
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        hasVideo = true
        videoName = name
        currentTime = 0
        duration = 0
        userIntentPlaying = false
        Task {
            if let loaded = try? await item.asset.load(.duration),
               loaded.seconds.isFinite, loaded.seconds > 0 {
                duration = loaded.seconds
            }
        }
    }

    func play() {
        guard hasVideo else { return }
        userIntentPlaying = true
        player.rate = playbackRate
    }

    func pause() {
        userIntentPlaying = false
        player.pause()
    }

    func togglePlayPause() {
        if userIntentPlaying {
            pause()
        } else {
            play()
        }
    }

    func seek(to seconds: Double) {
        let target = CMTime(seconds: max(seconds, 0), preferredTimescale: 600)
        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = max(seconds, 0)
    }

    func skip(by delta: Double) {
        seek(to: currentTime + delta)
    }

    func setRate(_ rate: Float) {
        playbackRate = rate
        if userIntentPlaying {
            player.rate = rate
        }
    }

    func setVolume(_ volume: Float) {
        player.volume = min(max(volume, 0), 1)
    }
}
