import SwiftUI

enum TVTab: Hashable {
    case matches
    case channels
    case player
    case merged
    case settings
}

/// جذر واجهة Apple TV: خمسة تبويبات علوية تناسب الريموت،
/// وكل صفحة بنية مستقلة مغلفة بـ AnyView حتى لا يتسلسل نوع
/// أي صفحة في نوع الجذر عند أول تخطيط.
struct TVContentView: View {
    @StateObject var engine = MatchEngine()
    @State private var selectedTab: TVTab = .matches

    var body: some View {
        TabView(selection: $selectedTab) {
            AnyView(TVMatchesView(engine: engine) {
                selectedTab = .player
            })
            .tabItem { Label("المباريات", systemImage: "sportscourt") }
            .tag(TVTab.matches)

            AnyView(TVChannelsView(engine: engine) {
                selectedTab = .player
            })
            .tabItem { Label("القنوات", systemImage: "tv") }
            .tag(TVTab.channels)

            AnyView(TVPlayerView(engine: engine))
                .tabItem {
                    // badge غير متاح على tvOS؛ مؤشر «مباشر» داخل عنوان التبويب.
                    Label(engine.isPlaying ? "المشغّل • مباشر" : "المشغّل",
                          systemImage: "play.rectangle.fill")
                }
                .tag(TVTab.player)

            AnyView(TVMergedView(engine: engine) {
                selectedTab = .player
            })
            .tabItem { Label("المدمجة", systemImage: "rectangle.stack.fill") }
            .tag(TVTab.merged)

            AnyView(TVSettingsView(engine: engine))
                .tabItem { Label("الإعدادات", systemImage: "gearshape.fill") }
                .tag(TVTab.settings)
        }
        .tint(MoalliqTheme.pink)
        .confirmationDialog(
            "تحذير: حد الاتصالات واحد",
            isPresented: Binding(
                get: { engine.connectionWarning != nil },
                set: { if !$0 { engine.cancelConnectionWarning() } }
            ),
            titleVisibility: .visible
        ) {
            Button("تجربة مسارات الصوت الداخلية") {
                engine.tryInternalAudioFromWarning()
                selectedTab = .player
            }
            Button("اختيار الصوت من مصدر آخر") {
                engine.chooseOtherAudioSourceFromWarning()
                selectedTab = .channels
            }
            Button("المتابعة على مسؤوليتي", role: .destructive) {
                engine.confirmConnectionWarning()
            }
            Button("إلغاء", role: .cancel) {
                engine.cancelConnectionWarning()
            }
        } message: {
            Text(engine.connectionWarning?.message ?? "")
        }
    }
}

/// غلاف صفحة تلفزيونية: عنوان كبير ومحتوى AnyView قابل للتمرير
/// بالريموت، بخلفية الهوية الداكنة نفسها.
struct TVPageView: View {
    let title: String
    let subtitle: String
    let content: AnyView

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                TVSectionTitle(title: title, subtitle: subtitle)
                content
            }
            .padding(.horizontal, 64)
            .padding(.vertical, 40)
        }
        .background(MoalliqTheme.pageBackground.ignoresSafeArea())
    }
}
