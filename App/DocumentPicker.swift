import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// منتقي مستندات أصلي UIDocumentPickerViewController عبر
/// UIViewControllerRepresentable، يُقدَّم من أعلى وحدة تحكم معروضة.
/// بديل موثوق عن SwiftUI fileImporter الذي لم يستجب عند المستخدم:
/// أنواع واسعة جداً تشمل m3u/m3u8 والنص والصوت وكل الملفات، والنسخ
/// asCopy يعطي التطبيق نسخته الخاصة فلا تنتهي صلاحية الرابط.
struct AudioDocumentPicker: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    var onPick: (URL) -> Void
    var onCancel: () -> Void
    var onError: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> UIViewController {
        let host = UIViewController()
        host.view.backgroundColor = .clear
        host.view.isUserInteractionEnabled = false
        return host
    }

    func updateUIViewController(_ host: UIViewController, context: Context) {
        context.coordinator.parent = self
        guard isPresented, !context.coordinator.isPresenting else { return }
        context.coordinator.isPresenting = true
        // تقديم بعد اكتمال تحديث الواجهة حتى لا يتعارض مع إغلاق ورقة.
        DispatchQueue.main.async {
            context.coordinator.present(from: host)
        }
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        var parent: AudioDocumentPicker
        var isPresenting = false

        init(parent: AudioDocumentPicker) {
            self.parent = parent
        }

        /// أنواع واسعة جداً: كل الملفات والبيانات والصوت والنص، مع
        /// امتدادي m3u/m3u8 صراحة. التحقق الحقيقي بالمحتوى بعد الاختيار.
        static var contentTypes: [UTType] {
            var types: [UTType] = [.item, .data, .content, .audio,
                                   .plainText, .text, .movie]
            for ext in ["m3u", "m3u8", "mp3", "m4a", "aac", "wav"] {
                if let type = UTType(filenameExtension: ext, conformingTo: .data),
                   !types.contains(type) {
                    types.append(type)
                }
            }
            return types
        }

        func present(from host: UIViewController) {
            guard let presenter = Self.topViewController(fallback: host) else {
                isPresenting = false
                ProblemLog.shared.log("منتقي الملفات",
                                      "تعذّر العثور على شاشة لتقديم منتقي المستندات")
                parent.isPresented = false
                parent.onError("تعذّر فتح منتقي الملفات. جرّب من قسم «مصدر ملف خارجي من الجوال» في الإعدادات، أو الصق محتوى الملف بدل رفعه.")
                return
            }
            let picker = UIDocumentPickerViewController(
                forOpeningContentTypes: Self.contentTypes, asCopy: true)
            picker.delegate = self
            picker.allowsMultipleSelection = false
            picker.shouldShowFileExtensions = true
            ProblemLog.shared.log("منتقي الملفات", "فتح منتقي المستندات الأصلي")
            presenter.present(picker, animated: true)
        }

        /// أعلى وحدة تحكم معروضة حالياً، عبر الأوراق والتنقل والتبويبات.
        static func topViewController(fallback: UIViewController) -> UIViewController? {
            let scenes = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
            let window = scenes.flatMap { $0.windows }.first(where: { $0.isKeyWindow })
                ?? scenes.flatMap { $0.windows }.first
            var top = window?.rootViewController ?? fallback
            // صعود محدود بلا دورات: سلسلة تقديم شاذة لا تعلّق التطبيق.
            for _ in 0..<20 {
                if let presented = top.presentedViewController,
                   presented !== top {
                    top = presented
                } else if let navigation = top as? UINavigationController,
                          let visible = navigation.visibleViewController,
                          visible !== top {
                    top = visible
                } else if let tab = top as? UITabBarController,
                          let selected = tab.selectedViewController,
                          selected !== top {
                    top = selected
                } else {
                    break
                }
            }
            return top
        }

        func documentPicker(_ controller: UIDocumentPickerViewController,
                            didPickDocumentsAt urls: [URL]) {
            isPresenting = false
            parent.isPresented = false
            guard let url = urls.first else {
                ProblemLog.shared.log("منتقي الملفات", "أُغلق المنتقي بلا ملف مختار")
                parent.onCancel()
                return
            }
            let ext = url.pathExtension.lowercased()
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            ProblemLog.shared.log(
                "منتقي الملفات",
                "اختير ملف بامتداد \(ext.isEmpty ? "بلا امتداد" : ext) وحجم \(size) بايت")
            parent.onPick(url)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            isPresenting = false
            parent.isPresented = false
            ProblemLog.shared.log("منتقي الملفات", "ألغى المستخدم اختيار الملف")
            parent.onCancel()
        }
    }
}
