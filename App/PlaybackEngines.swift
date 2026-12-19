import AVFoundation
import Foundation
#if os(tvOS)
import TVVLCKit
#else
import MobileVLCKit
#endif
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

/// غلاف VLCMediaPlayer لطرف واحد، مربوط مباشرة بـ MobileVLCKit
/// تماماً كما في Klash المجرب على جهاز المستخدم وبنفس أداة توقيعه:
/// الاستيراد المباشر يجعل الإطار مربوطاً بثنائي التطبيق ومضمّناً في
/// الحزمة عبر CocoaPods، فتوقّعه أداة التوقيع مع بقية الأطر.
///
/// بناء كائن VLCMediaPlayer نفسه كسول: لا يُبنى عند إقلاع التطبيق
/// ولا عند ظهور سطح الفيديو ولا عند ضبط الصوت، بل عند أول تحميل
/// أو تشغيل فعلي لطرف اختار المستخدم محركه VLC فقط. القيم المعلّقة
/// (سطح العرض ومستوى الصوت) تُحفظ وتُطبق لحظة إنشاء المشغّل.
@MainActor
final class VLCStreamPlayer: NSObject {
    /// كائن VLCMediaPlayer الحقيقي، يُبنى عند أول تحميل/تشغيل فقط.
    private var player: VLCMediaPlayer?
    private weak var pendingDrawable: UIView?
    private var pendingVolume: Double?
    var onReady: (() -> Void)?
    var onFailure: (() -> Void)?
    /// أول إشارة buffering/opening، للسجل ورسالة المحاولة فقط.
    var onBuffering: (() -> Void)?
    private(set) var isLoaded = false
    private var didReportReady = false
    private var didReportFailure = false
    private var didReportBuffering = false
    private var readinessTimer: Timer?

    var isPlaying: Bool {
        player?.isPlaying ?? false
    }
    var videoSize: CGSize {
        player?.videoSize ?? .zero
    }

    /// بناء كائن المشغّل الحقيقي مرة واحدة عند الحاجة الفعلية.
    private func ensurePlayer() -> VLCMediaPlayer {
        if let player { return player }
        let created = VLCMediaPlayer()
        created.delegate = self
        player = created
        if let pendingDrawable {
            created.drawable = pendingDrawable
        }
        if let pendingVolume {
            applyVolume(pendingVolume, to: created)
        }
        ProblemLog.shared.log("محركات", "بُني مشغّل VLC عند أول تشغيل فعلي")
        return created
    }

    func load(url: URL, isVideo: Bool) {
        stop()
        didReportReady = false
        didReportFailure = false
        didReportBuffering = false
        let player = ensurePlayer()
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
        startReadinessTimer()
    }

    /// بعض بثوث VLC تتقدم فعلياً قبل أن تصل حالة .playing إلى
    /// المفوض، أو تبقى buffering رغم بدء الصوت. فحص دوري قصير
    /// للتشغيل/الوقت يكشف الجاهزية أسرع وأدق من انتظار الحالة وحدها.
    private func startReadinessTimer() {
        readinessTimer?.invalidate()
        readinessTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkReadinessProgress()
            }
        }
    }

    private func stopReadinessTimer() {
        readinessTimer?.invalidate()
        readinessTimer = nil
    }

    private func checkReadinessProgress() {
        guard isLoaded, !didReportReady, !didReportFailure,
              let player else { return }
        let progressed = player.time.intValue > 0
        if player.isPlaying || player.state == .playing || progressed {
            reportReady()
        }
    }

    private func reportReady() {
        guard !didReportReady, !didReportFailure else { return }
        didReportReady = true
        stopReadinessTimer()
        onReady?()
    }

    private func reportFailure() {
        guard !didReportFailure else { return }
        didReportFailure = true
        stopReadinessTimer()
        onFailure?()
    }

    func play() {
        guard isLoaded else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        ensurePlayer().play()
    }

    func pause() {
        if let player, player.isPlaying { player.pause() }
    }

    /// إيقاف كامل يغلق الاتصال عند المزوّد فوراً.
    func stop() {
        stopReadinessTimer()
        if let player, isLoaded || player.media != nil {
            player.stop()
            player.media = nil
        }
        isLoaded = false
    }

    func setVolume(_ value: Double) {
        let clamped = min(max(value, 0), 1)
        pendingVolume = clamped
        if let player {
            applyVolume(clamped, to: player)
        }
    }

    private func applyVolume(_ value: Double, to player: VLCMediaPlayer) {
        // مستوى صفر يعني كتماً فعلياً؛ لا حاجة لخاصية كتم منفصلة.
        player.audio?.volume = Int32((value * 100).rounded())
    }

    func attach(to view: UIView?, force: Bool = false) {
        pendingDrawable = view
        // لا نبني المشغّل لمجرد ظهور السطح؛ الربط الفعلي عند التحميل.
        if let player, force || (player.drawable as? UIView) !== view {
            // إعادة تعيين صريحة عند دخول سطح جديد النافذة أو حصوله
            // على حجم حقيقي: ربط drawable بإطار صفري قبل التخطيط
            // يترك VLC بلا مخرج صورة (صوت بلا صورة) في ملء الشاشة.
            if force, view != nil {
                player.drawable = nil
            }
            player.drawable = view
        }
    }

    /// فصل السطح فقط إن كان هو الحالي، حتى لا يسرق سطح يُفكك
    /// مخرج سطح ملء الشاشة أو البطاقة الذي حل محله.
    func detach(from view: UIView) {
        if pendingDrawable === view {
            pendingDrawable = nil
        }
        if let player, (player.drawable as? UIView) === view {
            player.drawable = nil
        }
    }

    private func handleStateChanged() {
        guard isLoaded, let player else { return }
        switch player.state {
        case .playing:
            reportReady()
        case .buffering, .opening:
            if !didReportBuffering {
                didReportBuffering = true
                onBuffering?()
            }
            checkReadinessProgress()
        case .error:
            reportFailure()
        case .ended:
            // بث حي ينتهي وحده = انقطاع
            reportFailure()
        default:
            checkReadinessProgress()
        }
    }
}

extension VLCStreamPlayer: VLCMediaPlayerDelegate {
    nonisolated func mediaPlayerStateChanged(_ aNotification: Notification) {
        Task { @MainActor [weak self] in
            self?.handleStateChanged()
        }
    }

    nonisolated func mediaPlayerTimeChanged(_ aNotification: Notification) {
        Task { @MainActor [weak self] in
            self?.checkReadinessProgress()
        }
    }
}

/// سطح فيديو VLC بملء الإطار. الربط الحقيقي يحدث عند دخول
/// العرض النافذة وعند أول تخطيط بحجم غير صفري، لا لحظة إنشائه
/// بإطار صفري؛ هذا سبب اختفاء الصورة في ملء الشاشة مع بقاء الصوت.
struct VLCVideoSurfaceView: UIViewRepresentable {
    let streamPlayer: VLCStreamPlayer
    var isActive: Bool = true

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: VLCSurfaceView,
                      context: Context) -> CGSize {
        CGSize(width: proposal.width ?? 320, height: proposal.height ?? 180)
    }

    func makeUIView(context: Context) -> VLCSurfaceView {
        let view = VLCSurfaceView()
        view.backgroundColor = .black
        view.clipsToBounds = true
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.onReadyToAttach = { [weak streamPlayer] surface in
            streamPlayer?.attach(to: surface, force: true)
        }
        if isActive { streamPlayer.attach(to: view) }
        return view
    }

    func updateUIView(_ view: VLCSurfaceView, context: Context) {
        view.onReadyToAttach = { [weak streamPlayer] surface in
            streamPlayer?.attach(to: surface, force: true)
        }
        if isActive {
            streamPlayer.attach(to: view)
            if view.window != nil, view.bounds.width > 0, view.bounds.height > 0 {
                view.setNeedsLayout()
            }
        } else {
            streamPlayer.detach(from: view)
        }
    }

    static func dismantleUIView(_ view: VLCSurfaceView, coordinator: ()) {
        view.onReadyToAttach = nil
    }
}

/// عرض سطح VLC يعلن جاهزيته للربط بعد دخول النافذة وبعد أول
/// تخطيط بحجم حقيقي، فيعيد المشغّل ربط drawable عندها قسراً.
final class VLCSurfaceView: UIView {
    var onReadyToAttach: ((VLCSurfaceView) -> Void)?
    private var didAttachWithSize = false

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            didAttachWithSize = false
            setNeedsLayout()
            if bounds.width > 0, bounds.height > 0 {
                didAttachWithSize = true
                onReadyToAttach?(self)
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if window != nil, !didAttachWithSize,
           bounds.width > 0, bounds.height > 0 {
            didAttachWithSize = true
            onReadyToAttach?(self)
        }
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
