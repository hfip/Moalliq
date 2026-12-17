import AVFoundation
import Darwin
import Foundation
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

/// غلاف VLCMediaPlayer لطرف واحد، محمّل ديناميكياً بالكامل.
///
/// لا استيراد ولا ربط مباشر بـ MobileVLCKit: ثنائي التطبيق لا يحمل
/// أمر تحميل للإطار، فلا يلمسه dyld عند الإقلاع إطلاقاً ولا يستطيع
/// أي خلل في توقيعه أو تحميله إسقاط التطبيق قبل ظهور الواجهة.
/// يُفتح الإطار بـ dlopen فقط عند أول تشغيل فعلي لطرف اختار
/// المستخدم محركه VLC، وأي فشل تحميل يتحول لرسالة فشل تشغيل
/// عادية داخل التطبيق بدل كراش فوري. الإطار نفسه ما زال مضمّناً
/// في الحزمة عبر CocoaPods كما في Klash المجرب.
@MainActor
final class VLCStreamPlayer: NSObject {
    /// كائن VLCMediaPlayer الحقيقي، يُبنى عند أول تحميل/تشغيل فقط.
    private var player: NSObject?
    private nonisolated(unsafe) var stateObserver: NSObjectProtocol?
    private weak var pendingDrawable: UIView?
    private var pendingVolume: Double?
    var onReady: (() -> Void)?
    var onFailure: (() -> Void)?
    private(set) var isLoaded = false
    private var didReportReady = false
    private var didReportFailure = false

    /// حالة تحميل الإطار مرة واحدة لكل عملية التطبيق.
    private static var frameworkLoadAttempted = false
    private static var frameworkLoaded = false

    var isPlaying: Bool {
        (player?.value(forKey: "playing") as? NSNumber)?.boolValue ?? false
    }
    var videoSize: CGSize {
        (player?.value(forKey: "videoSize") as? NSValue)?.cgSizeValue ?? .zero
    }

    // استدعاء Objective-C صريح النوع عبر objc_msgSend: perform بلا
    // وسيط afterDelay يطابق perform(_:with:afterDelay:) فيعيد Void
    // ويفشل التجميع، لذا لا نستخدم perform إطلاقاً في هذا الملف.
    private typealias ObjCMessageWithObject =
        @convention(c) (AnyObject, Selector, AnyObject?) -> Unmanaged<AnyObject>?
    private typealias ObjCMessageNoArguments =
        @convention(c) (AnyObject, Selector) -> Unmanaged<AnyObject>?

    private static func sendMessage(to target: AnyObject, selector: Selector,
                                    argument: AnyObject?) -> NSObject? {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2),
                                 "objc_msgSend") else { return nil }
        let message = unsafeBitCast(symbol, to: ObjCMessageWithObject.self)
        return message(target, selector, argument)?.takeUnretainedValue() as? NSObject
    }

    private static func sendMessage(to target: NSObject, selector: Selector) {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2),
                                 "objc_msgSend") else { return }
        let message = unsafeBitCast(symbol, to: ObjCMessageNoArguments.self)
        _ = message(target, selector)
    }

    /// فتح MobileVLCKit من داخل حزمة التطبيق عند الحاجة فقط.
    /// يعيد false دون أي كراش إن غاب الإطار أو رفض النظام تحميله
    /// (توقيع ناقص مثلاً)، فيُبلَّغ فشل التشغيل للمستخدم بدل السقوط.
    private static func loadFrameworkIfNeeded() -> Bool {
        if frameworkLoadAttempted { return frameworkLoaded }
        frameworkLoadAttempted = true
        guard let frameworksPath = Bundle.main.privateFrameworksPath else {
            ProblemLog.shared.log("محركات", "تعذر تحميل VLC: لا مسار أطر في الحزمة")
            return false
        }
        let path = frameworksPath + "/MobileVLCKit.framework/MobileVLCKit"
        guard FileManager.default.fileExists(atPath: path) else {
            ProblemLog.shared.log("محركات", "تعذر تحميل VLC: الإطار غير مضمّن في الحزمة")
            return false
        }
        if dlopen(path, RTLD_NOW | RTLD_GLOBAL) != nil,
           NSClassFromString("VLCMediaPlayer") != nil,
           NSClassFromString("VLCMedia") != nil {
            frameworkLoaded = true
            ProblemLog.shared.log("محركات", "حُمّل إطار VLC ديناميكياً عند أول تشغيل")
            return true
        }
        let reason = dlerror().map { String(cString: $0) } ?? "سبب غير معروف"
        // سبب dlopen قد يحمل مسار الحزمة فقط؛ لا روابط ولا بيانات مستخدم.
        ProblemLog.shared.log("محركات", "تعذر تحميل VLC ديناميكياً: \(reason)")
        return false
    }

    /// بناء كائن المشغّل الحقيقي بعد تحميل الإطار، مرة واحدة.
    private func ensurePlayer() -> NSObject? {
        if let player { return player }
        guard Self.loadFrameworkIfNeeded(),
              let playerClass = NSClassFromString("VLCMediaPlayer") as? NSObject.Type
        else { return nil }
        let created = playerClass.init()
        player = created
        stateObserver = NotificationCenter.default.addObserver(
            forName: Notification.Name("VLCMediaPlayerStateChanged"),
            object: created, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.handleStateChanged() }
        }
        if let pendingDrawable {
            created.setValue(pendingDrawable, forKey: "drawable")
        }
        if let pendingVolume {
            applyVolume(pendingVolume, to: created)
        }
        return created
    }

    func load(url: URL, isVideo: Bool) {
        stop()
        didReportReady = false
        didReportFailure = false
        guard let player = ensurePlayer(),
              let mediaClass = NSClassFromString("VLCMedia") else {
            isLoaded = false
            if !didReportFailure {
                didReportFailure = true
                onFailure?()
            }
            return
        }
        // VLCMedia(url:) عبر المصنع الكلاسيكي دون ربط مباشر.
        let media = Self.sendMessage(to: mediaClass as AnyObject,
                                     selector: Selector("mediaWithURL:"),
                                     argument: url as NSURL)
        guard let media else {
            isLoaded = false
            if !didReportFailure {
                didReportFailure = true
                onFailure?()
            }
            return
        }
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
        _ = Self.sendMessage(to: media, selector: Selector("addOptions:"),
                             argument: options as NSDictionary)
        player.setValue(media, forKey: "media")
        isLoaded = true
    }

    func play() {
        guard isLoaded, let player = ensurePlayer() else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        Self.sendMessage(to: player, selector: Selector("play"))
    }

    func pause() {
        if isPlaying, let player { Self.sendMessage(to: player, selector: Selector("pause")) }
    }

    /// إيقاف كامل يغلق الاتصال عند المزوّد فوراً.
    func stop() {
        if let player, isLoaded || player.value(forKey: "media") != nil {
            Self.sendMessage(to: player, selector: Selector("stop"))
            player.setValue(nil, forKey: "media")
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

    private func applyVolume(_ value: Double, to player: NSObject) {
        guard let audio = player.value(forKey: "audio") as? NSObject else { return }
        audio.setValue(NSNumber(value: Int32((value * 100).rounded())),
                       forKey: "volume")
        audio.setValue(NSNumber(value: value == 0), forKey: "muted")
    }

    func attach(to view: UIView?) {
        pendingDrawable = view
        // لا نبني المشغّل لمجرد ظهور السطح؛ الربط الفعلي عند التحميل.
        if let player, (player.value(forKey: "drawable") as? UIView) !== view {
            player.setValue(view, forKey: "drawable")
        }
    }

    /// VLCMediaPlayerState: stopped 0, opening 1, buffering 2,
    /// ended 3, error 4, playing 5, paused 6, esAdded 7.
    private func handleStateChanged() {
        guard isLoaded, let player else { return }
        let state = (player.value(forKey: "state") as? NSNumber)?.intValue ?? -1
        switch state {
        case 5: // playing
            if !didReportReady {
                didReportReady = true
                onReady?()
            }
        case 4: // error
            if !didReportFailure {
                didReportFailure = true
                onFailure?()
            }
        case 3: // ended: بث حي ينتهي وحده = انقطاع
            if !didReportFailure {
                didReportFailure = true
                onFailure?()
            }
        default:
            break
        }
    }

    deinit {
        if let stateObserver {
            NotificationCenter.default.removeObserver(stateObserver)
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
