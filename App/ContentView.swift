import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// تبويبات «معلّق» الخمسة في الدوك السفلي.
enum AppTab: Hashable {
    case matches
    case channels
    case player
    case merged
    case settings
}

/// جذر واجهة «معلّق» 3.3.2: تطبيق IPTV مباريات بدوك سفلي من خمسة
/// تبويبات، كل صفحة لغرضها، بدل الصفحة الواحدة المكدّسة سابقاً.
/// كل الروابط والمصادر يدخلها المستخدم بنفسه؛ لا قنوات مدمجة.
struct ContentView: View {
    @StateObject var engine = MatchEngine()

    @State var selectedTab: AppTab = .matches

    @State var videoURLText = ""
    @State var audioURLText = ""
    @State var channelSearch = ""
    @State var sliderOffset: Double = 0
    @State var isEditingOffset = false

    // مصادر القنوات
    @State var newSourceKind: SourceKind = .xtream
    @State var newSourceName = ""
    @State var newSourceHost = ""
    @State var newSourceUsername = ""
    @State var newSourcePassword = ""
    @State var newSourcePlaylistURL = ""
    @State var selectedSourceId: UUID?
    @State var channelTab = 0
    @State var categoryFilter: String?
    @State var sportsOnly = false

    // تبسيط دليل المباريات: بحث وفلتر وعرض تدريجي
    @State var matchSearch = ""
    @State var matchFilter: MatchFilter = .today
    @State var matchVisibleLimit = 20

    // الشاشة الكاملة وصورة داخل صورة على المشغّل نفسه
    @State var showFullScreenPlayer = false
    @StateObject var pictureInPicture = PictureInPictureManager()

    // مباريات اليوم وتبديل الصوت السريع
    @State var showMatchDetail = false
    @State var showAudioSwitch = false
    @State var matchAddSearch = ""
    @State var matchPasteLink = ""
    @State var switchPasteLink = ""
    // تبديل الصوت بخطوتين: اشتراكاتي أولاً، ثم قنوات الاشتراك المختار
    // للصوت فقط. النتائج مخزنة خارج مسار الرسم حفاظاً على الأداء.
    @State var switchSourceId: UUID?
    @State var switchSearch = ""
    @State var switchSportsOnly = true
    @State var cachedSwitchChannels: [SourceChannel] = []
    @State var cachedSwitchHasMore = false
    @State var switchSearchTask: Task<Void, Never>?
    // ملفات الصوتيات: رفع من الجهاز أو رابط، ثم أصواتها بالبحث
    @State var showAudioFileImporter = false
    /// منتقي الملفات يُقدَّم من جذر التطبيق لا من داخل ورقة تبديل
    /// الصوت؛ تقديم ورقة فوق ورقة كان يجعل الزر بلا أي أثر. إن فُتح
    /// من الورقة أُغلقت أولاً ثم أُعيد فتحها بعد الاختيار أو الإلغاء.
    @State var reopenAudioSwitchAfterFileImport = false
    @State var audioFileLinkText = ""
    @State var switchAudioLibraryId: UUID?
    @State var audioVoiceSearch = ""
    @State var cachedAudioVoices: [AudioVoice] = []
    @State var cachedAudioVoicesHasMore = false
    @State var audioVoiceSearchTask: Task<Void, Never>?
    @State var audioTokenText = ""
    @State var audioTokenParameterText = ""
    // بديل لصق محتوى الملف وقائمة الصوتيات المحفوظة وسجل المشاكل
    @State var showPasteAudioContent = false
    @State var pasteAudioContentText = ""
    @State var pasteAudioContentName = ""
    @State var reopenAudioSwitchAfterPaste = false
    @State var showSavedAudioVoices = false
    @State var savedVoiceSearch = ""
    @State var problemLogCopied = false

    // محرر القناة المدمجة
    @State var showMergedEditor = false
    @State var editingSetupId: UUID?
    @State var mergedName = ""
    @State var mergedVideoDelayMs = 0
    @State var mergedAudioDelayMs = 0

    // قوائم مفلترة مخزنة: تُحسب عند تغيّر البيانات/البحث/الفلتر فقط،
    // لا داخل body عند كل إعادة رسم (كان سبب تعليق صفحة القنوات).
    @State var cachedFilteredChannels: [SourceChannel] = []
    @State var cachedSportsChannelCount = 0
    @State var cachedFilteredMatches: [MatchEvent] = []

    // تأكيدات مسح البيانات من الإعدادات
    @State var confirmClearRecents = false
    @State var confirmClearFavorites = false
    @State var confirmDeleteMerged = false

    var body: some View {
        TabView(selection: $selectedTab) {
            MatchesTabView {
                AnyView(matchesCard)
            }
            .tabItem { Label("المباريات", systemImage: "sportscourt") }
            .tag(AppTab.matches)

            ChannelsTabView {
                AnyView(channelsCard)
            }
            .tabItem { Label("القنوات", systemImage: "tv") }
            .tag(AppTab.channels)

            PlayerTabView {
                AnyView(
                    VStack(alignment: .leading, spacing: 16) {
                        if !engine.hasAnyStream {
                            EmptyStateView(
                                systemImage: "play.rectangle",
                                title: "لا مباراة مختارة بعد",
                                message: "اختر مباراة من تبويب المباريات أو قناتين من تبويب القنوات، أو الصق رابطين مباشرين بالأسفل.",
                                actionTitle: "تصفح مباريات اليوم"
                            ) {
                                selectedTab = .matches
                            }
                            .cardStyle()
                        }
                        erased(playerCard)
                        erased(controlsCard)
                        erased(originalAudioCard)
                        erased(connectionCard)
                        erased(syncCard)
                        erased(streamCard(kind: .video))
                        erased(streamCard(kind: .audio))
                    }
                )
            }
            .tabItem { Label("المشغّل", systemImage: "play.rectangle.fill") }
            .badge(engine.isPlaying ? Text("مباشر") : nil)
            .tag(AppTab.player)

            MergedTabView {
                AnyView(setupsCard)
            }
            .tabItem { Label("المدمجة", systemImage: "rectangle.stack.fill") }
            .tag(AppTab.merged)

            SettingsTabView {
                AnyView(
                    VStack(alignment: .leading, spacing: 16) {
                        erased(sourcesCard)
                        erased(audioFilesCard)
                        erased(problemLogCard)
                        erased(PlaybackSettingsCardView(engine: engine))
                        erased(CloudSyncSettingsCardView(engine: engine))
                        erased(dataSettingsCard)
                        erased(aboutCard)
                        erased(howToCard)
                        erased(footerNote)
                    }
                )
            }
            .tabItem { Label("الإعدادات", systemImage: "gearshape.fill") }
            .tag(AppTab.settings)
        }
        .task {
            refreshChannelCache()
            refreshMatchCache()
        }
        .onChange(of: channelCacheInputKey) { _, _ in refreshChannelCache() }
        .onChange(of: matchCacheInputKey) { _, _ in refreshMatchCache() }
        .onChange(of: selectedTab) { _, _ in
            refreshChannelCache()
            refreshMatchCache()
        }
        .tint(MoalliqTheme.pink)
        .toolbarBackground(Color.black.opacity(0.85), for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .onChange(of: engine.targetOffset) { _, newValue in
            if !isEditingOffset {
                sliderOffset = newValue
            }
        }
        .sheet(isPresented: $showMergedEditor) {
            AnyView(mergedEditorSheet)
        }
        .sheet(isPresented: $showMatchDetail) {
            AnyView(matchDetailSheet)
        }
        .sheet(isPresented: $showAudioSwitch) {
            AnyView(audioSwitchSheet)
        }
        .background {
            // منتقي المستندات لا يُبنى إلا عند طلبه فعلياً؛ لا أثر له
            // في إقلاع التطبيق ولا في بناء الواجهة الأول.
            if showAudioFileImporter {
                AnyView(
                    AudioDocumentPicker(
                        isPresented: $showAudioFileImporter,
                        onPick: { url in handleAudioDocumentPick(url) },
                        onCancel: { handleAudioDocumentCancel() },
                        onError: { message in handleAudioDocumentError(message) }
                    )
                    .frame(width: 0, height: 0)
                )
            }
        }
        .sheet(isPresented: $showPasteAudioContent) {
            AnyView(pasteAudioContentSheet)
        }
        .sheet(isPresented: $showSavedAudioVoices) {
            AnyView(savedAudioVoicesSheet)
        }
        .fullScreenCover(isPresented: $showFullScreenPlayer) {
            AnyView(
                FullScreenPlayerContainerView(
                    engine: engine,
                    isPresented: $showFullScreenPlayer
                )
            )
            .environment(\.layoutDirection, .rightToLeft)
            .onAppear { requestInterfaceOrientation(.landscape) }
            .onDisappear { requestInterfaceOrientation(.portrait) }
        }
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
        .confirmationDialog("مسح آخر الروابط؟", isPresented: $confirmClearRecents,
                            titleVisibility: .visible) {
            Button("مسح آخر روابط الفيديو والصوت", role: .destructive) {
                engine.clearAllRecents()
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("سيُحذف آخر 10 روابط فيديو وآخر 10 روابط صوت محفوظة على هذا الجهاز.")
        }
        .confirmationDialog("مسح المفضلة والمؤخراً؟", isPresented: $confirmClearFavorites,
                            titleVisibility: .visible) {
            Button("مسح المفضلة والمؤخراً", role: .destructive) {
                engine.clearFavoritesAndRecents()
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("ستُحذف قنواتك المفضلة وقائمة القنوات الحديثة من هذا الجهاز.")
        }
        .confirmationDialog("حذف كل القنوات المدمجة؟", isPresented: $confirmDeleteMerged,
                            titleVisibility: .visible) {
            Button("حذف كل القنوات المدمجة", role: .destructive) {
                engine.deleteAllSetups()
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("ستُحذف كل قنواتك المدمجة المحفوظة وإعدادات تأخيرها، ولا يمكن التراجع.")
        }
    }

    /// حد محو نوع بين البطاقات الثقيلة وصفحتها: يمنع تسلسل نوع كل
    /// بطاقة في نوع عام متداخل واحد عند أول تخطيط للجذر.
    func erased<Content: View>(_ content: Content) -> AnyView {
        AnyView(content)
    }

    // MARK: - مساعدات مشتركة

    func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.headline)
            .foregroundStyle(.white)
    }

    func setField(_ text: String, kind: StreamKind) {
        switch kind {
        case .video: videoURLText = text
        case .audio: audioURLText = text
        }
    }

    func loadFromField(kind: StreamKind) {
        let text = kind == .video ? videoURLText : audioURLText
        engine.load(kind: kind, urlString: text, autoplay: kind == .video)
    }

    func pasteAndLoad(kind: StreamKind) {
        guard let text = UIPasteboard.general.string?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            engine.statusMessage = "الحافظة فارغة. انسخ رابط البث أولاً ثم اضغط الزر."
            return
        }
        setField(text, kind: kind)
        engine.load(kind: kind, urlString: text, autoplay: kind == .video)
    }
}

/// غلاف صفحة غير عام: محتواه AnyView، فلا يدخل نوع محتوى أي
/// تبويب في نوع غلافه أو نوع جذر التبويبات.
struct TabPageView: View {
    let title: String
    let subtitle: String
    let content: AnyView

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.largeTitle.bold())
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Rectangle()
                        .fill(MoalliqTheme.accentGradient)
                        .frame(width: 56, height: 4)
                        .clipShape(Capsule())
                        .padding(.top, 4)
                }
                content
            }
            .padding(16)
            .padding(.bottom, 8)
        }
        .background(MoalliqTheme.pageBackground.ignoresSafeArea())
    }
}

/// كل تبويب بنية View مستقلة حقيقية. إغلاق بناء المحتوى يُستدعى
/// داخل جسم التبويب نفسه ويعيد AnyView، فلا تتسلسل أنواع بطاقات
/// التبويبات الخمسة في نوع ContentView.body عند أول رسم.
struct MatchesTabView: View {
    let makeContent: () -> AnyView

    var body: some View {
        TabPageView(
            title: "المباريات",
            subtitle: "مباريات اليوم من دليل اشتراكك، وقنواتها الناقلة بأرقامها وأصواتها.",
            content: makeContent()
        )
    }
}

struct ChannelsTabView: View {
    let makeContent: () -> AnyView

    var body: some View {
        TabPageView(
            title: "القنوات",
            subtitle: "ابحث في قنوات مصادرك واختر قناة الصورة وقناة الصوت.",
            content: makeContent()
        )
    }
}

struct PlayerTabView: View {
    let makeContent: () -> AnyView

    var body: some View {
        TabPageView(
            title: "المشغّل",
            subtitle: "الصورة والتعليق العربي متزامنين، مع تبديل صوت سريع.",
            content: makeContent()
        )
    }
}

struct MergedTabView: View {
    let makeContent: () -> AnyView

    var body: some View {
        TabPageView(
            title: "المدمجة",
            subtitle: "قنواتك المدمجة المحفوظة: صورة وصوت وتأخير، بضغطة واحدة.",
            content: makeContent()
        )
    }
}

struct SettingsTabView: View {
    let makeContent: () -> AnyView

    var body: some View {
        TabPageView(
            title: "الإعدادات",
            subtitle: "المصادر والاشتراكات والتشغيل والبيانات وحول التطبيق.",
            content: makeContent()
        )
    }
}

/// حاوية الشاشة الكاملة مستقلة عن جذر التبويبات، وشرط سطح
/// VLC/آبل داخلها معزول بـ AnyView في كل فرع.
struct FullScreenPlayerContainerView: View {
    @ObservedObject var engine: MatchEngine
    @Binding var isPresented: Bool

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                Color.black
                surface
                    .frame(width: geometry.size.width,
                           height: geometry.size.height)
                if !engine.videoHasPicture, !engine.videoIsAudioOnly {
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("جارٍ تجهيز الصورة…")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(width: geometry.size.width,
                           height: geometry.size.height)
                    .allowsHitTesting(false)
                }
                Button {
                    isPresented = false
                } label: {
                    Label("إغلاق", systemImage: "xmark.circle.fill")
                        .font(.headline)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.black.opacity(0.55), in: Capsule())
                        .foregroundStyle(.white)
                }
                .padding(16)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .ignoresSafeArea()
        .background(Color.black.ignoresSafeArea())
    }

    private var surface: AnyView {
        if engine.videoEngineKind == .vlc,
           let vlc = engine.vlcPlayer(for: .video, create: true) {
            return AnyView(VLCVideoSurfaceView(streamPlayer: vlc))
        }
        // نفس سطح البطاقة بطبقة AVPlayerLayer وحجم صريح من
        // GeometryReader، بدل AVPlayerViewController داخل غطاء
        // SwiftUI الذي قد يبقى بإطار صفري فيُسمع الصوت بلا صورة.
        return AnyView(VideoSurfaceView(player: engine.videoPlayer))
    }
}
