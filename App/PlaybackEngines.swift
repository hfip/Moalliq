import AVFoundation
import Foundation
import MobileVLCKit
import SwiftUI
import UIKit

/// محرك تشغيل طرف واحد (صورة أو صوت). الافتراضي مشغّل آبل حتى
/// تبقى تجربة المستخدم الحالية كما هي؛ VLC خيار صريح للبثوث التي
/// يرفضها AVPlayer (صوت خام بلا امتداد، MPEG-TS، تحدي خادم).
enum PlaybackEngineKind: String, CaseIterable, Identifiable {
    case apple
    case vlc

    var id: String { rawValue }
    var title: String {
        switch self {
        case .apple: return "مشغّل آبل"
        case .vlc: return "VLC"
        }
    }
    var shortTitle: String {
        switch self {
        case .apple: return "آبل"
        case .vlc: return "VLC"
        }
    }
}

/// غلاف VLCMediaPlayer لطرف واحد. يُبنى كسولاً عند أول اختيار VLC
/// فقط، فلا يثقل إقلاع التطبيق ولا يمس تجربة مشغّل آبل الافتراضية.
@MainActor
final class VLCStreamPlayer: NSObject, VLCMediaPlayerDelegate {
    let player = VLCMediaPlayer()
    var onReady: (() -> Void)?
    var onFailure: (() -> Void)?
    private(set) var isLoaded = false
    private var didReportReady = false
    private var didReportFailure = false

    override init() {
        super.init()
        player.delegate = self
    }

    var isPlaying: Bool { player.isPlaying }
    var videoSize: CGSize { player.videoSize }

    func load(url: URL, isVideo: Bool) {
        stop()
        didReportReady = false
        didReportFailure = false
        let media = VLCMedia(url: url)
        // خيارات محافظة لبث حي منخفض التأخير. لا نغيّر User-Agent:
        // بعض خوادم الصوتيات تقبل هوية VLC وترفض غيرها بتحدي دخول.
        var options: [String: Any] = [
            "network-caching": 1000,
            "live-caching": 1000,
            "clock-jitter": 0,
            "clock-synchro": 0,
            "http-reconnect": true
        ]
        if !isVideo {
            options["no-video"] = true
        }
        media.addOptions(options)
        player.media = media
        isLoaded = true
    }

    func play() {
        guard isLoaded else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        player.play()
    }

    func pause() {
        if player.isPlaying { player.pause() }
    }

    /// إيقاف كامل يغلق الاتصال عند المزوّد فوراً.
    func stop() {
        if isLoaded || player.media != nil {
            player.stop()
        }
        player.media = nil
        isLoaded = false
    }

    func setVolume(_ value: Double) {
        let clamped = min(max(value, 0), 1)
        player.audio?.volume = Int32((clamped * 100).rounded())
        player.audio?.isMuted = clamped == 0
    }

    func attach(to view: UIView?) {
        if (player.drawable as? UIView) !== view {
            player.drawable = view
        }
    }

    nonisolated func mediaPlayerStateChanged(_ aNotification: Notification) {
        Task { @MainActor [weak self] in
            guard let self, self.isLoaded else { return }
            switch self.player.state {
            case .playing:
                if !self.didReportReady {
                    self.didReportReady = true
                    self.onReady?()
                }
            case .error:
                if !self.didReportFailure {
                    self.didReportFailure = true
                    self.onFailure?()
                }
            case .ended:
                // بث حي ينتهي وحده = انقطاع؛ عامله كفشل إن لم يجهز،
                // وإن كان يعمل فأبلغ أيضاً ليعيد المستخدم المحاولة.
                if !self.didReportFailure {
                    self.didReportFailure = true
                    self.onFailure?()
                }
            default:
                break
            }
        }
    }
}

/// سطح فيديو VLC بملء الإطار، يعيد ربط drawable عند عودة العرض.
struct VLCVideoSurfaceView: UIViewRepresentable {
    let streamPlayer: VLCStreamPlayer
    var isActive: Bool = true

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIView,
                      context: Context) -> CGSize {
        CGSize(width: proposal.width ?? 320, height: proposal.height ?? 180)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .black
        view.clipsToBounds = true
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        if isActive { streamPlayer.attach(to: view) }
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        if isActive {
            streamPlayer.attach(to: view)
        }
    }

    static func dismantleUIView(_ view: UIView, coordinator: ()) {
        // لا نفصل هنا إن كانت الشاشة الكاملة تستخدم العرض نفسه؛
        // الفصل الصريح عند إغلاق البث أو تبديل المحرك.
    }
}

/// شاشة كاملة VLC على المشغّل نفسه دون إعادة تحميل، مع زر إغلاق.
/// صورة داخل صورة غير متاحة مع VLC وتبقى لمشغّل آبل فقط.
struct VLCFullScreenView: View {
    let streamPlayer: VLCStreamPlayer
    let onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VLCVideoSurfaceView(streamPlayer: streamPlayer)
                .ignoresSafeArea()
            VStack {
                HStack {
                    Button {
                        onClose()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.largeTitle)
                            .foregroundStyle(.white)
                            .padding(12)
                    }
                    .accessibilityLabel("إغلاق الشاشة الكاملة")
                    Spacer()
                }
                Spacer()
            }
        }
    }
}
