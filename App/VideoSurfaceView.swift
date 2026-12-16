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

    /// يتذكر آخر طبقة أُبلغ عنها حتى لا يُستدعى onLayerReady
    /// (ومعه configure لـPiP) عند كل تحديث واجهة أثناء التشغيل.
    final class Coordinator {
        weak var reportedLayer: AVPlayerLayer?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.backgroundColor = .black
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = isActive ? player : nil
        context.coordinator.reportedLayer = view.playerLayer
        onLayerReady?(view.playerLayer)
        return view
    }

    func updateUIView(_ view: PlayerLayerView, context: Context) {
        let target = isActive ? player : nil
        if view.playerLayer.player !== target {
            view.playerLayer.player = target
        }
        if context.coordinator.reportedLayer !== view.playerLayer {
            context.coordinator.reportedLayer = view.playerLayer
            onLayerReady?(view.playerLayer)
        }
    }
}

final class PlayerLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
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
            return
        }
        self.layer = layer
        let controller = AVPictureInPictureController(playerLayer: layer)
        controller?.delegate = self
        controller?.canStartPictureInPictureAutomaticallyFromInline = true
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
        controller.allowsPictureInPicturePlayback = true
        controller.canStartPictureInPictureAutomaticallyFromInline = true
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
