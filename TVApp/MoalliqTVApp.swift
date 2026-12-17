import SwiftUI

/// نقطة دخول «معلّق» على Apple TV: واجهة عربية RTL داكنة
/// بتركيز ريموت واضح، ومنطق التشغيل والمصادر والمزامنة نفسه
/// المشترك مع آيفون. لا قنوات أو روابط مدمجة؛ كل شيء من المستخدم.
@main
struct MoalliqTVApp: App {
    var body: some Scene {
        WindowGroup {
            TVContentView()
                .environment(\.layoutDirection, .rightToLeft)
                .preferredColorScheme(.dark)
        }
    }
}
