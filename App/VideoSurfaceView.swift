import AVFoundation
import AVKit
import SwiftUI
import UIKit

/// سطح فيديو بطبقة AVPlayerLayer حقيقية حتى تعمل الشاشة الكاملة
/// وصورة داخل صورة PiP على مشغّل المباراة نفسه دون إعادة تحميل البث.
struct VideoSurfaceView: UIViewRepresentable {
    let player: AVPlayer
    /// عند عرض الشاشة الكاملة يُفصل المشغّل عن الطبقة المدمجة حتى
    /// لا تتنافس طبقتان على المشغّل نفسه.
    var isActive: Bool = true
    var onLayerReady: ((AVPlayerLayer) -> Void)?

    final class Coordinator {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    /// حجم صريح من مقترح SwiftUI: بلا هذا قد ينهار إطار العرض
    /// (لا حجم جوهري لطبقة AVPlayerLayer) فيُسمع الصوت ولا تظهر صورة.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: PlayerLayerView,
                      context: Context) -> CGSize {
        CGSize(width: proposal.width ?? 320, height: proposal.height ?? 180)
    }

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.backgroundColor = .black
        view.clipsToBounds = true
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.backgroundColor = UIColor.black.cgColor
        view.setPlayer(isActive ? player : nil)
        onLayerReady?(view.playerLayer)
        return view
    }

    func updateUIView(_ view: PlayerLayerView, context: Context) {
        // إعادة ربط دائمة رخيصة (فحص هوية فقط): تضمن عودة الصورة بعد
        // تبديل تبويب أو إغلاق الشاشة الكاملة أو إعادة إنشاء العرض،
        // دون حلقات تحديث. مدير PiP نفسه يتجاهل الطبقة نفسها.
        view.setPlayer(isActive ? player : nil)
        view.playerLayer.frame = view.bounds
        onLayerReady?(view.playerLayer)
    }

    static func dismantleUIView(_ view: PlayerLayerView, coordinator: Coordinator) {
        view.setPlayer(nil)
    }
}

final class PlayerLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    /// بلا تحويل قسري: طبقة احتياطية إن تغيّر نوع الطبقة لأي سبب،
    /// فلا يكرش بناء المشغّل عند الإقلاع أو تبديل التبويب.
    private lazy var fallbackLayer = AVPlayerLayer()
    var playerLayer: AVPlayerLayer {
        (layer as? AVPlayerLayer) ?? fallbackLayer
    }

    /// المشغّل المطلوب عرضه؛ يُعاد ربطه عند عودة العرض للنافذة.
    private weak var desiredPlayer: AVPlayer?

    func setPlayer(_ player: AVPlayer?) {
        desiredPlayer = player
        if playerLayer.player !== player {
            playerLayer.player = player
        }
        playerLayer.frame = bounds
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        playerLayer.frame = bounds
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            if playerLayer.player !== desiredPlayer {
                playerLayer.player = desiredPlayer
            }
            playerLayer.frame = bounds
        }
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: UIView.noIntrinsicMetric)
    }
}

/// مدير صورة داخل صورة على طبقة الفيديو المدمجة نفسها.
@MainActor
final class PictureInPictureManager: NSObject, ObservableObject,
    AVPictureInPictureControllerDelegate {
    @Published private(set) var isPossible = false
    @Published private(set) var isActive = false

    private var controller: AVPictureInPictureController?
    private var possibleObservation: NSKeyValueObservation?
    private weak var layer: AVPlayerLayer?

    func configure(layer: AVPlayerLayer) {
        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            isPossible = false
            return
        }
        if self.layer === layer, controller != nil {
            // الطبقة نفسها: لا إعادة إنشاء، فقط تحديث إمكانية PiP
            // إن تغيّرت (مثلاً بعد ربط المشغّل أو جاهزية البث).
            let possible = controller?.isPictureInPicturePossible ?? false
            if isPossible != possible {
                Task { @MainActor [weak self] in self?.isPossible = possible }
            }
            return
        }
        self.layer = layer
        let controller = AVPictureInPictureController(playerLayer: layer)
        controller?.delegate = self
#if os(iOS)
        controller?.canStartPictureInPictureAutomaticallyFromInline = true
#endif
        self.controller = controller
        let possible = controller?.isPictureInPicturePossible ?? false
        if isPossible != possible {
            // configure يُستدعى أثناء تحديث الواجهة؛ النشر المؤجل يتجنب
            // تغيير حالة SwiftUI في منتصف التحديث.
            Task { @MainActor [weak self] in self?.isPossible = possible }
        }
        possibleObservation?.invalidate()
        possibleObservation = controller?.observe(
            \.isPictureInPicturePossible, options: [.new]
        ) { [weak self] observed, _ in
            let possible = observed.isPictureInPicturePossible
            Task { @MainActor [weak self] in
                self?.isPossible = possible
            }
        }
    }

    func toggle() {
        guard let controller else { return }
        if controller.isPictureInPictureActive {
            controller.stopPictureInPicture()
        } else if controller.isPictureInPicturePossible {
            controller.startPictureInPicture()
        }
    }

    nonisolated func pictureInPictureControllerWillStartPictureInPicture(
        _ pictureInPictureController: AVPictureInPictureController
    ) {
        Task { @MainActor [weak self] in self?.isActive = true }
    }

    nonisolated func pictureInPictureControllerDidStopPictureInPicture(
        _ pictureInPictureController: AVPictureInPictureController
    ) {
        Task { @MainActor [weak self] in self?.isActive = false }
    }

    nonisolated func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        failedToStartPictureInPictureWithError error: Error
    ) {
        Task { @MainActor [weak self] in self?.isActive = false }
    }
}

/// شاشة كاملة على AVPlayer نفسه: لا إعادة تحميل ولا قطع للبث،
/// مع زر إغلاق واضح ودعم PiP من عناصر تحكم النظام.
struct FullScreenPlayerView: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.showsPlaybackControls = true
#if os(iOS)
        controller.allowsPictureInPicturePlayback = true
        controller.canStartPictureInPictureAutomaticallyFromInline = true
#endif
        controller.videoGravity = .resizeAspect
        controller.view.backgroundColor = .black
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if controller.player !== player {
            controller.player = player
        }
    }

    static func dismantleUIViewController(
        _ controller: AVPlayerViewController, coordinator: ()
    ) {
        // فصل المشغّل عن طبقة الشاشة الكاملة حتى تعود الطبقة المدمجة
        // لعرضه فوراً دون تنافس.
        controller.player = nil
    }
}

#if os(iOS)
/// طلب اتجاه أفقي للشاشة الكاملة وعمودي عند العودة، عبر مشهد النافذة.
@MainActor
func requestInterfaceOrientation(_ orientation: UIInterfaceOrientationMask) {
    guard let scene = UIApplication.shared.connectedScenes
        .compactMap({ $0 as? UIWindowScene })
        .first(where: { $0.activationState == .foregroundActive })
        ?? UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene }).first else {
        return
    }
    scene.requestGeometryUpdate(.iOS(interfaceOrientations: orientation)) { _ in }
}
#endif
