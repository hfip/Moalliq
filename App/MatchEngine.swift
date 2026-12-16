import AVFoundation
import Foundation

/// حالة بث واحد (فيديو أو صوت) كما تظهر للمستخدم.
enum StreamState: Equatable {
    case idle
    case loading
    case ready
    case failed(String)

    var title: String {
        switch self {
        case .idle: return "لم يُحمَّل بعد"
        case .loading: return "جارٍ التحميل…"
        case .ready: return "جاهز"
        case .failed: return "تعذّر التشغيل"
        }
    }
}

/// محرك المباراة في «معلّق»: مشغّلا AVPlayer مستقلان، واحد لقناة الفيديو
/// وآخر لصوت التعليق العربي، مع مزامنة بالإزاحة الزمنية.
///
/// آلية المزامنة صادقة تقنياً مع البث الحي: لا يوجد seek موثوق في بث مباشر،
/// فتأخير الصوت عن الصورة يتم بإيقاف مشغّل الصوت مؤقتاً مدة الفرق بينما
/// تستمر الصورة، وتقديم الصوت يتم بإيقاف الفيديو مؤقتاً مدة الفرق بينما
/// يستمر الصوت. عند التشغيل أو «المزامنة من البث المباشر» يعود الطرفان
/// إلى الحافة الحية ثم تُطبَّق الإزاحة من جديد.
@MainActor
final class MatchEngine: ObservableObject {
    // المشغّلان
    let videoPlayer = AVPlayer()
    let audioPlayer = AVPlayer()

    // حالة كل بث
    @Published private(set) var videoState: StreamState = .idle
    @Published private(set) var audioState: StreamState = .idle
    @Published private(set) var videoName: String = ""
    @Published private(set) var audioName: String = ""

    /// نية التشغيل الموحّدة للمباراة كلها.
    @Published private(set) var isPlaying = false

    // مستويات الصوت (0...1)
    @Published var originalVolume: Double = 0 {
        didSet {
            defaults.set(originalVolume, forKey: Keys.originalVolume)
            applyVolumes()
        }
    }
    @Published var commentaryVolume: Double = 1 {
        didSet {
            defaults.set(commentaryVolume, forKey: Keys.commentaryVolume)
            applyVolumes()
        }
    }

    /// الإزاحة المطلوبة بالثواني: موجبة = الصوت متأخر عن الصورة،
    /// سالبة = الصوت متقدم على الصورة.
    @Published private(set) var targetOffset: Double = 0

    /// عدّاد الانتظار أثناء تطبيق الإزاحة، ووصف الطرف المنتظر.
    @Published private(set) var waitRemaining: Double?
    @Published private(set) var waitDescription: String?

    @Published var statusMessage: String?

    // المزامنة التلقائية وتأخير البدء لكل مصدر (ملي ثانية)
    @Published private(set) var offsetSource: OffsetSource = .manual
    @Published private(set) var isAutoSyncing = false
    @Published var autoSyncMessage: String?
    @Published var autoRecheckEnabled = false {
        didSet {
            defaults.set(autoRecheckEnabled, forKey: Keys.autoRecheck)
            if autoRecheckEnabled { startAutoRecheck() } else { stopAutoRecheck() }
        }
    }
    @Published var videoDelayMs: Int = 0
    @Published var audioDelayMs: Int = 0

    // مصادر القنوات المحفوظة وقنواتها ومفضلاتها
    @Published private(set) var sources: [IPTVSource] = []
    @Published private(set) var channelsBySource: [UUID: [SourceChannel]] = [:]
    @Published private(set) var categoriesBySource: [UUID: [XtreamCategory]] = [:]
    @Published private(set) var accountSummaryBySource: [UUID: String] = [:]
    @Published private(set) var loadingSourceId: UUID?
    @Published var sourceMessage: String?
    @Published private(set) var favoriteChannels: [SavedChannel] = []
    @Published private(set) var recentChannels: [SavedChannel] = []
    @Published private(set) var selectedVideoRef: ChannelRef?
    @Published private(set) var selectedAudioRef: ChannelRef?

    // مسارات الصوت الداخلية في قناة الفيديو ووضع الاتصال الواحد
    @Published private(set) var internalAudioTracks: [InternalAudioTrack] = []
    @Published private(set) var selectedInternalAudioTrackId: Int?
    @Published private(set) var useInternalAudio = false
    @Published var singleConnectionMode = true {
        didSet { defaults.set(singleConnectionMode, forKey: Keys.singleConnection) }
    }
    @Published var connectionWarning: ConnectionWarning?
    @Published var connectionMessage: String?

    // مباريات اليوم من دليل البرامج EPG
    @Published private(set) var matches: [MatchEvent] = []
    @Published private(set) var isLoadingMatches = false
    @Published var matchesMessage: String?
    @Published var showAllProgrammes = false {
        didSet { defaults.set(showAllProgrammes, forKey: Keys.showAllProgrammes) }
    }
    @Published private(set) var matchesSourceId: UUID?
    /// المباراة المفتوحة حالياً، لتبديل الصوت السريع أثناء المشاهدة.
    @Published private(set) var currentMatch: MatchEvent?

    // القوائم والقنوات
    @Published private(set) var channels: [Channel] = []
    @Published private(set) var playlistKind: StreamKind = .video
    @Published private(set) var isLoadingPlaylist = false
    @Published var playlistMessage: String?

    // آخر الروابط والإعدادات المحفوظة (محلياً فقط)
    @Published private(set) var recentVideoLinks: [String] = []
    @Published private(set) var recentAudioLinks: [String] = []
    @Published private(set) var setups: [MatchSetup] = []

    private var videoURL: URL?
    private var audioURL: URL?
    private var internalAudioGroup: AVMediaSelectionGroup?
    private var internalAudioOptions: [AVMediaSelectionOption] = []
    private var preferredInternalAudioLanguage: String?
    private var pendingConnectionAction: (() -> Void)?
    private var pendingCancelAction: (() -> Void)?
    private var pendingPairKey: String?
    private var confirmedPairKey: String?
    var autoRecheckTask: Task<Void, Never>?

    /// الإزاحة المحققة فعلياً الآن أثناء التشغيل.
    private var appliedOffset: Double = 0
    private var waitTask: Task<Void, Never>?
    private var waitingKind: StreamKind?
    private var waitStartedAt: Date?
    private var waitTotal: Double = 0

    private var videoStatusObservation: NSKeyValueObservation?
    private var audioStatusObservation: NSKeyValueObservation?
    private var notificationTokens: [NSObjectProtocol] = []

    private let defaults = UserDefaults.standard
    private enum Keys {
        static let recentVideo = "moalliq.recentVideoLinks"
        static let recentAudio = "moalliq.recentAudioLinks"
        static let setups = "moalliq.matchSetups"
        static let sources = "moalliq.sources"
        static let favorites = "moalliq.favoriteChannels"
        static let recentChannels = "moalliq.recentChannels"
        static let autoRecheck = "moalliq.autoRecheck"
        static let singleConnection = "moalliq.singleConnectionMode"
        static let originalVolume = "moalliq.originalVolume"
        static let commentaryVolume = "moalliq.commentaryVolume"
        static let showAllProgrammes = "moalliq.showAllProgrammes"
    }

    // مفاتيح الحفظ التي تحتاجها امتدادات المحرك
    var sourcesDefaultsKey: String { Keys.sources }
    var favoritesDefaultsKey: String { Keys.favorites }
    var recentChannelsDefaultsKey: String { Keys.recentChannels }
    var setupsDefaultsKey: String { Keys.setups }
    var userDefaults: UserDefaults { defaults }
    var currentVideoURL: URL? { videoURL }
    var currentAudioURL: URL? { audioURL }

    init() {
        videoPlayer.automaticallyWaitsToMinimizeStalling = true
        audioPlayer.automaticallyWaitsToMinimizeStalling = true
        videoPlayer.volume = 0
        audioPlayer.volume = 1

        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback)
        try? session.setActive(true)

        recentVideoLinks = defaults.stringArray(forKey: Keys.recentVideo) ?? []
        recentAudioLinks = defaults.stringArray(forKey: Keys.recentAudio) ?? []
        if let data = defaults.data(forKey: Keys.setups),
           let decoded = try? JSONDecoder().decode([MatchSetup].self, from: data) {
            setups = decoded
        }
        if let data = defaults.data(forKey: Keys.sources),
           let decoded = try? JSONDecoder().decode([IPTVSource].self, from: data) {
            sources = decoded
        }
        if let data = defaults.data(forKey: Keys.favorites),
           let decoded = try? JSONDecoder().decode([SavedChannel].self, from: data) {
            favoriteChannels = decoded
        }
        if let data = defaults.data(forKey: Keys.recentChannels),
           let decoded = try? JSONDecoder().decode([SavedChannel].self, from: data) {
            recentChannels = decoded
        }
        singleConnectionMode = defaults.object(forKey: Keys.singleConnection) == nil
            ? true
            : defaults.bool(forKey: Keys.singleConnection)
        autoRecheckEnabled = defaults.bool(forKey: Keys.autoRecheck)
        originalVolume = defaults.object(forKey: Keys.originalVolume) == nil
            ? 0
            : min(max(defaults.double(forKey: Keys.originalVolume), 0), 1)
        commentaryVolume = defaults.object(forKey: Keys.commentaryVolume) == nil
            ? 1
            : min(max(defaults.double(forKey: Keys.commentaryVolume), 0), 1)
        showAllProgrammes = defaults.bool(forKey: Keys.showAllProgrammes)
        applyVolumes()
        if autoRecheckEnabled {
            startAutoRecheck()
        }
    }

    // مساعدات حالة للامتدادات (المصادر والمزامنة التلقائية)
    func setSources(_ value: [IPTVSource]) { sources = value }
    func setChannels(_ value: [SourceChannel], for sourceId: UUID) { channelsBySource[sourceId] = value }
    func setCategories(_ value: [XtreamCategory], for sourceId: UUID) { categoriesBySource[sourceId] = value }
    func setAccountSummary(_ value: String?, for sourceId: UUID) { accountSummaryBySource[sourceId] = value }
    func setLoadingSourceId(_ value: UUID?) { loadingSourceId = value }
    func setFavoriteChannels(_ value: [SavedChannel]) { favoriteChannels = value }
    func setRecentChannels(_ value: [SavedChannel]) { recentChannels = value }
    func setSelectedRef(_ ref: ChannelRef?, kind: StreamKind) {
        if kind == .video { selectedVideoRef = ref } else { selectedAudioRef = ref }
    }
    func setSourceMaxConnections(_ value: Int?, for sourceId: UUID) {
        guard let index = sources.firstIndex(where: { $0.id == sourceId }) else { return }
        sources[index].maxConnections = value
        if let data = try? JSONEncoder().encode(sources) {
            defaults.set(data, forKey: Keys.sources)
        }
    }
    func maxConnections(for sourceId: UUID?) -> Int? {
        guard let sourceId else { return nil }
        return sources.first(where: { $0.id == sourceId })?.maxConnections
    }
    func setMatches(_ value: [MatchEvent]) { matches = value }
    func setIsLoadingMatches(_ value: Bool) { isLoadingMatches = value }
    func setMatchesSourceId(_ value: UUID?) { matchesSourceId = value }
    func setCurrentMatch(_ value: MatchEvent?) { currentMatch = value }
    func setOffsetSource(_ value: OffsetSource) { offsetSource = value }

    /// بعد تبديل الصوت أثناء المشاهدة: إعادة تطبيق الإزاحة على الصوت الجديد
    /// دون إيقاف الصورة. الصوت الجديد يبدأ من الحافة الحية، فيُنتظر الفرق.
    func reapplyOffsetAfterAudioSwitch() {
        guard isPlaying, hasVideo, hasAudio, !useInternalAudio else { return }
        settlePartialWait()
        cancelWait()
        appliedOffset = 0
        let effective = targetOffset + Double(audioDelayMs - videoDelayMs) / 1000.0
        if effective != 0 {
            beginWait(delta: effective)
        }
    }
    func setIsAutoSyncing(_ value: Bool) { isAutoSyncing = value }
    func setTargetOffsetValue(_ value: Double) { targetOffset = value }
    func persistSetupsPublic() { persistSetups() }
    func replaceSetups(_ value: [MatchSetup]) { setups = value }
    func resyncApplyingDelays() {
        isPlaying = true
        Task { await syncToLiveEdgeAndApplyOffset() }
    }

    deinit {
        videoStatusObservation?.invalidate()
        audioStatusObservation?.invalidate()
        for token in notificationTokens {
            NotificationCenter.default.removeObserver(token)
        }
    }

    var hasVideo: Bool { videoURL != nil }
    /// صوت خارجي فعّال؛ في وضع الصوت الداخلي لا يوجد مشغّل صوت ثانٍ.
    var hasAudio: Bool { audioURL != nil && !useInternalAudio }
    var hasAnyStream: Bool { hasVideo || hasAudio }

    func applyVolumes() {
        videoPlayer.volume = Float(min(max(useInternalAudio ? commentaryVolume : originalVolume, 0), 1))
        audioPlayer.volume = Float(min(max(commentaryVolume, 0), 1))
    }

    // MARK: - حالة الاتصالات ووضع الاتصال الواحد

    private var selectionPairKey: String? {
        guard let video = selectedVideoRef, let audio = selectedAudioRef,
              let sourceId = video.sourceId, sourceId == audio.sourceId else { return nil }
        return "\(sourceId.uuidString)|\(video.channelKey ?? "")|\(audio.channelKey ?? "")"
    }

    /// المصدر الذي سيُستهلك منه اتصالان رغم أن حدّه اتصال واحد، إن وُجد.
    var singleConnectionRiskSource: IPTVSource? {
        guard singleConnectionMode, !useInternalAudio,
              let video = selectedVideoRef, let audio = selectedAudioRef,
              let sourceId = video.sourceId, sourceId == audio.sourceId,
              maxConnections(for: sourceId) == 1,
              selectionPairKey != confirmedPairKey else { return nil }
        return sources.first(where: { $0.id == sourceId })
    }

    var connectionStatusText: String {
        if useInternalAudio, hasVideo {
            return "اتصال واحد: الصوت من داخل القناة"
        }
        if let video = selectedVideoRef, let audio = selectedAudioRef,
           let sourceId = video.sourceId, sourceId == audio.sourceId,
           hasVideo, hasAudio {
            return "اتصالان من المصدر نفسه"
        }
        if hasVideo, hasAudio {
            return "مصدران مختلفان"
        }
        if hasVideo || hasAudio {
            return "اتصال واحد"
        }
        return "لا بث محمّل بعد"
    }

    var connectionStatusDetail: String {
        if useInternalAudio, hasVideo {
            return "الصوت العربي من مسار داخلي في بث الفيديو نفسه، فلا يُفتح بث ثانٍ ولا تحتاج مزامنة."
        }
        if let risk = singleConnectionRiskSource {
            return "تحذير: حد اشتراك «\(risk.name)» اتصال واحد، وقناتا الصورة والصوت منه معاً قد تُحسبان اتصالين."
        }
        if hasVideo, hasAudio,
           let video = selectedVideoRef, let audio = selectedAudioRef,
           video.sourceId != nil, video.sourceId == audio.sourceId {
            return "قناتان مختلفتان من الخادم نفسه تعني بثّين عند المزوّد؛ تأكد أن اشتراكك يسمح باتصالين."
        }
        if hasVideo, hasAudio {
            return "الصوت من مصدر مختلف، فلا يستهلك اتصالاً من اشتراك الصورة. هذا هو الخيار الأسلم عند حد اتصال واحد."
        }
        return "قناتان مختلفتان من الخادم نفسه = بثّان = اتصالان عند المزوّد، ولا توجد حيلة محلية تلغي ذلك. الحلول: مسار صوت داخلي، أو صوت من مصدر آخر."
    }

    /// يعرض تحذير الاتصال الواحد ويؤجل الإجراء حتى تأكيد صريح. يعيد true إن أمكن المتابعة فوراً.
    @discardableResult
    func guardSingleConnection(pending: @escaping () -> Void) -> Bool {
        guard let risk = singleConnectionRiskSource else { return true }
        pendingConnectionAction = pending
        pendingPairKey = selectionPairKey
        connectionWarning = ConnectionWarning(
            sourceName: risk.name,
            message: "حد اشتراك «\(risk.name)» اتصال واحد، واخترت قناة الصورة وقناة الصوت منه معاً. تشغيلهما قد يُحسب اتصالين، فيقطع المزوّد أحدهما أو يعرّض الحساب للإيقاف. الأسلم: مسار صوت عربي داخل قناة الفيديو إن وُجد، أو صوت من مصدر آخر لا يستهلك اتصالاً من هذا الاشتراك."
        )
        return false
    }

    func confirmConnectionWarning() {
        confirmedPairKey = pendingPairKey
        let action = pendingConnectionAction
        pendingCancelAction = nil
        pendingConnectionAction = nil
        pendingPairKey = nil
        connectionWarning = nil
        action?()
    }

    func cancelConnectionWarning() {
        let cancel = pendingCancelAction
        pendingCancelAction = nil
        pendingConnectionAction = nil
        pendingPairKey = nil
        connectionWarning = nil
        cancel?()
    }

    func chooseOtherAudioSourceFromWarning() {
        cancelConnectionWarning()
        connectionMessage = "اختر قناة الصوت من مصدر آخر (قائمة صوتية أو اشتراك ثانٍ أو رابط مباشر)؛ عندها لا يستهلك الصوت اتصالاً من اشتراك الصورة."
    }

    func tryInternalAudioFromWarning() {
        cancelConnectionWarning()
        guard hasVideo else {
            connectionMessage = "حمّل قناة الفيديو أولاً، ثم افتح بطاقة «الاتصال والصوت الداخلي» لتجربة مسارات صوتها."
            return
        }
        if internalAudioTracks.isEmpty {
            connectionMessage = "لا مسارات صوت داخلية ظاهرة في قناة الفيديو الحالية. اختر الصوت من مصدر آخر، أو تابع على مسؤوليتك."
            return
        }
        let track = internalAudioTracks.first(where: { $0.isArabic }) ?? internalAudioTracks.first
        if let track {
            selectInternalAudioTrack(track.id)
        }
    }

    // MARK: - تحميل البث

    /// يحمّل رابط بث مباشر في المشغّل المناسب. يعيد true إن كان الرابط صالحاً.
    @discardableResult
    func load(kind: StreamKind, urlString: String, name: String? = nil,
              rememberLink: Bool = true, ref: ChannelRef? = nil,
              connectionConfirmed: Bool = false) -> Bool {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            statusMessage = "الرابط غير صالح. الصق رابط بث مباشر يبدأ بـ http أو https."
            return false
        }

        // وضع الاتصال الواحد: لا يُفتح البث الثاني من مصدر حدّه 1 قبل تأكيد صريح،
        // لأن مجرد تحميل العنصر يطلب البث من الخادم.
        if !connectionConfirmed, singleConnectionMode, kind == .audio || !useInternalAudio {
            let prospectiveVideo = kind == .video ? ref : selectedVideoRef
            let prospectiveAudio = kind == .audio ? ref : selectedAudioRef
            if let videoRef = prospectiveVideo, let audioRef = prospectiveAudio,
               let sourceId = videoRef.sourceId, sourceId == audioRef.sourceId,
               maxConnections(for: sourceId) == 1 {
                let pairKey = "\(sourceId.uuidString)|\(videoRef.channelKey ?? "")|\(audioRef.channelKey ?? "")"
                if pairKey != confirmedPairKey {
                    let previousRef = kind == .video ? selectedVideoRef : selectedAudioRef
                    let wasInternalAudio = useInternalAudio
                    setSelectedRef(ref, kind: kind)
                    // تحميل صوت خارجي يعني ترك الصوت الداخلي؛ نعكس ذلك مؤقتاً
                    // حتى يرى حارس التحذير الخطر، ونعيده عند الإلغاء.
                    if kind == .audio { useInternalAudio = false }
                    pendingCancelAction = { [weak self] in
                        guard let self else { return }
                        self.setSelectedRef(previousRef, kind: kind)
                        self.useInternalAudio = wasInternalAudio
                        self.applyVolumes()
                    }
                    _ = guardSingleConnection { [weak self] in
                        _ = self?.load(kind: kind, urlString: trimmed, name: name,
                                       rememberLink: rememberLink, ref: ref,
                                       connectionConfirmed: true)
                    }
                    return false
                }
            }
        }

        statusMessage = nil
        setSelectedRef(ref, kind: kind)
        if kind == .audio {
            // اختيار صوت خارجي صراحة يلغي وضع الصوت الداخلي.
            useInternalAudio = false
        }

        let item = AVPlayerItem(url: url)
        switch kind {
        case .video:
            closeStream(kind: .video)
            videoURL = url
            videoName = name ?? linkTitle(trimmed)
            videoState = .loading
            internalAudioTracks = []
            selectedInternalAudioTrackId = nil
            internalAudioGroup = nil
            internalAudioOptions = []
            videoPlayer.replaceCurrentItem(with: item)
            observe(item: item, kind: .video)
            inspectInternalAudioTracks(for: item)
            if rememberLink { remember(link: trimmed, kind: .video) }
        case .audio:
            closeStream(kind: .audio)
            audioURL = url
            audioName = name ?? linkTitle(trimmed)
            audioState = .loading
            audioPlayer.replaceCurrentItem(with: item)
            observe(item: item, kind: .audio)
            if rememberLink { remember(link: trimmed, kind: .audio) }
        }
        applyVolumes()

        if isPlaying, waitingKind != kind, kind == .video || !useInternalAudio {
            // بث جديد أثناء التشغيل: يبدأ من الحافة الحية، والإزاحة الحالية
            // تبقى تقريبية حتى يضغط المستخدم «مزامنة من البث المباشر».
            player(for: kind).play()
        }
        return true
    }

    private func player(for kind: StreamKind) -> AVPlayer {
        kind == .video ? videoPlayer : audioPlayer
    }

    /// إغلاق بث فوراً وإلغاء تحميله حتى لا يبقى اتصال معلّق عند المزوّد.
    /// الرابط والاختيار يبقيان لإعادة التشغيل لاحقاً.
    func closeStream(kind: StreamKind) {
        let player = player(for: kind)
        player.pause()
        player.replaceCurrentItem(with: nil)
        switch kind {
        case .video:
            videoStatusObservation?.invalidate()
            videoStatusObservation = nil
            if videoURL != nil { videoState = .idle }
        case .audio:
            audioStatusObservation?.invalidate()
            audioStatusObservation = nil
            if audioURL != nil { audioState = .idle }
        }
    }

    /// إعادة إنشاء عناصر المشغّلين بعد إغلاقهما عند الإيقاف.
    private func ensureLoadedItems() {
        if let videoURL, videoPlayer.currentItem == nil {
            let item = AVPlayerItem(url: videoURL)
            videoState = .loading
            videoPlayer.replaceCurrentItem(with: item)
            observe(item: item, kind: .video)
            inspectInternalAudioTracks(for: item)
        }
        if !useInternalAudio, let audioURL, audioPlayer.currentItem == nil {
            let item = AVPlayerItem(url: audioURL)
            audioState = .loading
            audioPlayer.replaceCurrentItem(with: item)
            observe(item: item, kind: .audio)
        }
        applyVolumes()
    }

    // MARK: - مسارات الصوت الداخلية في قناة الفيديو

    /// فحص مسارات الصوت المتاحة داخل بث الفيديو نفسه واختيار العربية تلقائياً.
    private func inspectInternalAudioTracks(for item: AVPlayerItem) {
        Task { [weak self] in
            let group = try? await item.asset.loadMediaSelectionGroup(for: .audible)
            guard let self, self.videoPlayer.currentItem === item else { return }
            guard let group, !group.options.isEmpty else {
                self.internalAudioTracks = []
                self.selectedInternalAudioTrackId = nil
                self.internalAudioGroup = nil
                self.internalAudioOptions = []
                if self.useInternalAudio {
                    self.useInternalAudio = false
                    self.applyVolumes()
                    self.connectionMessage = "قناة الفيديو الحالية لا تحتوي مسارات صوت متعددة، فعاد التطبيق للصوت الخارجي."
                }
                return
            }
            self.internalAudioGroup = group
            self.internalAudioOptions = group.options
            self.internalAudioTracks = group.options.enumerated().map { index, option in
                InternalAudioTrack(
                    id: index,
                    name: option.displayName,
                    languageCode: option.locale?.language.languageCode?.identifier
                        ?? option.extendedLanguageTag
                )
            }
            // الاختيار التلقائي: لغة محفوظة من قناة مدمجة، ثم العربية،
            // ثم المسار الحالي في البث، ثم الأول.
            var chosen: InternalAudioTrack?
            if let preferred = self.preferredInternalAudioLanguage {
                chosen = self.internalAudioTracks.first {
                    $0.languageCode?.lowercased().hasPrefix(preferred.lowercased()) == true
                }
            }
            if chosen == nil {
                chosen = self.internalAudioTracks.first(where: { $0.isArabic })
            }
            if chosen == nil,
               let current = item.currentMediaSelection.selectedMediaOption(in: group),
               let index = group.options.firstIndex(of: current) {
                chosen = self.internalAudioTracks.first(where: { $0.id == index })
            }
            chosen = chosen ?? self.internalAudioTracks.first
            self.selectedInternalAudioTrackId = chosen?.id

            if self.useInternalAudio {
                self.applyInternalAudioSelection()
            } else if let chosen, chosen.isArabic, self.audioURL == nil {
                // لا صوت خارجي مختاراً والعربية موجودة داخل القناة:
                // تفعيلها فوراً باتصال واحد ومزامنة كاملة.
                self.enableInternalAudio()
                self.connectionMessage = "وجدت مسار صوت عربي داخل قناة الفيديو وفعّلته: اتصال واحد ومزامنة كاملة دون بث صوت ثانٍ."
            } else if self.internalAudioTracks.contains(where: { $0.isArabic }) {
                self.connectionMessage = "قناة الفيديو تحتوي مسار صوت عربي داخلياً؛ فعّله من بطاقة «الاتصال والصوت الداخلي» ليعمل باتصال واحد."
            }
        }
    }

    private func applyInternalAudioSelection() {
        guard let item = videoPlayer.currentItem,
              let group = internalAudioGroup,
              let id = selectedInternalAudioTrackId,
              internalAudioOptions.indices.contains(id) else { return }
        item.select(internalAudioOptions[id], in: group)
    }

    func selectInternalAudioTrack(_ id: Int) {
        guard internalAudioTracks.contains(where: { $0.id == id }) else { return }
        selectedInternalAudioTrackId = id
        preferredInternalAudioLanguage = internalAudioTracks.first(where: { $0.id == id })?.languageCode
        enableInternalAudio()
    }

    /// تفعيل الصوت من داخل قناة الفيديو وإغلاق مشغّل الصوت الخارجي فوراً.
    func enableInternalAudio() {
        guard hasVideo, !internalAudioTracks.isEmpty else {
            connectionMessage = "لا مسارات صوت داخلية متاحة في قناة الفيديو الحالية."
            return
        }
        useInternalAudio = true
        cancelWait()
        closeStream(kind: .audio)
        applyInternalAudioSelection()
        applyVolumes()
        connectionMessage = "اتصال واحد: الصوت من داخل القناة، ومشغّل الصوت الخارجي أُغلق."
        if isPlaying {
            ensureLoadedItems()
            videoPlayer.play()
        }
    }

    /// العودة للصوت الخارجي المختار سابقاً إن وُجد.
    func disableInternalAudio() {
        useInternalAudio = false
        applyVolumes()
        if let audioURL {
            _ = load(kind: .audio, urlString: audioURL.absoluteString,
                     name: audioName.isEmpty ? nil : audioName,
                     rememberLink: false, ref: selectedAudioRef)
            connectionMessage = "عاد الصوت الخارجي. \(connectionStatusText)."
        } else {
            connectionMessage = "اختر قناة صوت خارجية، ويُفضَّل أن تكون من مصدر مختلف عن مصدر الصورة عند حد اتصال واحد."
        }
    }

    private func observe(item: AVPlayerItem, kind: StreamKind) {
        let observation = item.observe(\.status, options: [.new]) { [weak self] observedItem, _ in
            let status = observedItem.status
            Task { @MainActor [weak self] in
                guard let self else { return }
                // تجاهل عناصر استُبدلت ببث أحدث.
                guard self.player(for: kind).currentItem === observedItem else { return }
                switch status {
                case .readyToPlay:
                    self.setState(.ready, kind: kind)
                    if self.isPlaying, self.waitingKind != kind {
                        self.player(for: kind).play()
                    }
                case .failed:
                    self.setState(.failed(self.failureText(for: kind)), kind: kind)
                default:
                    break
                }
            }
        }
        switch kind {
        case .video:
            videoStatusObservation?.invalidate()
            videoStatusObservation = observation
        case .audio:
            audioStatusObservation?.invalidate()
            audioStatusObservation = observation
        }

        let token = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.player(for: kind).currentItem === item else { return }
                self.setState(.failed(self.failureText(for: kind)), kind: kind)
            }
        }
        notificationTokens.append(token)
    }

    private func setState(_ state: StreamState, kind: StreamKind) {
        switch kind {
        case .video: videoState = state
        case .audio: audioState = state
        }
        if case .failed(let message) = state {
            statusMessage = message
        }
    }

    private func failureText(for kind: StreamKind) -> String {
        switch kind {
        case .video:
            return "تعذّر تشغيل قناة الفيديو. تأكد أن الرابط بث مباشر يعمل (m3u8) وأنه لا يحتاج تسجيل دخول."
        case .audio:
            return "تعذّر تشغيل صوت التعليق. تأكد أن رابط الصوت بث مباشر يعمل ولا يحتاج تسجيل دخول."
        }
    }

    // MARK: - التشغيل الموحّد والمزامنة

    func togglePlayPause() {
        if isPlaying {
            pause()
        } else {
            play()
        }
    }

    /// تشغيل من الحافة الحية للطرفين ثم تطبيق الإزاحة المطلوبة.
    func play() {
        guard hasAnyStream else {
            statusMessage = "حمّل رابط قناة الفيديو ورابط صوت التعليق أولاً."
            return
        }
        guard guardSingleConnection(pending: { [weak self] in self?.play() }) else { return }
        statusMessage = nil
        isPlaying = true
        Task { await syncToLiveEdgeAndApplyOffset() }
    }

    /// إيقاف وإغلاق البثين فوراً حتى لا يبقى اتصال معلّق عند المزوّد.
    /// الروابط والاختيارات تبقى، والتشغيل التالي يعيد التحميل والمزامنة.
    func pause() {
        isPlaying = false
        cancelWait()
        closeStream(kind: .video)
        closeStream(kind: .audio)
        internalAudioTracks = []
        selectedInternalAudioTrackId = nil
        internalAudioGroup = nil
        internalAudioOptions = []
        // الإيقاف يفسد الإزاحة في بث حي؛ التشغيل التالي يزامن من الحافة الحية.
        appliedOffset = 0
        statusMessage = "أُوقف التشغيل وأُغلق البثان لتحرير الاتصال عند المزوّد. اضغط «تشغيل المباراة» للعودة من البث المباشر."
    }

    /// إعادة الطرفين إلى الحافة الحية وتطبيق الإزاحة من جديد.
    func syncFromLive() {
        guard hasAnyStream else {
            statusMessage = "حمّل رابط قناة الفيديو ورابط صوت التعليق أولاً."
            return
        }
        guard guardSingleConnection(pending: { [weak self] in self?.syncFromLive() }) else { return }
        statusMessage = nil
        isPlaying = true
        Task { await syncToLiveEdgeAndApplyOffset() }
    }

    private func syncToLiveEdgeAndApplyOffset() async {
        cancelWait()
        appliedOffset = 0
        ensureLoadedItems()

        // إيقاف مؤقت أثناء القفز للحافة الحية حتى يبدأ الطرفان معاً.
        videoPlayer.pause()
        audioPlayer.pause()
        // انتظار جاهزية الطرفين أولاً حتى لا تُحسب الإزاحة أثناء التخزين المؤقت.
        if hasVideo { await waitForReady(videoPlayer) }
        if hasAudio { await waitForReady(audioPlayer) }
        guard isPlaying else { return }
        if hasVideo { await seekToLiveEdge(videoPlayer) }
        if hasAudio { await seekToLiveEdge(audioPlayer) }
        guard isPlaying else { return }

        if hasVideo { videoPlayer.play() }
        if hasAudio { audioPlayer.play() }

        let effectiveOffset = targetOffset
            + Double(audioDelayMs - videoDelayMs) / 1000.0
        if effectiveOffset != 0, hasVideo, hasAudio {
            beginWait(delta: effectiveOffset)
        }
    }

    /// انتظار جاهزية بث للتشغيل بمهلة قصوى، حتى تبدأ المزامنة من نقطة معلومة.
    private func waitForReady(_ player: AVPlayer) async {
        for _ in 0..<100 {
            if !isPlaying { return }
            guard let item = player.currentItem else { return }
            if item.status == .readyToPlay || item.status == .failed { return }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    private func seekToLiveEdge(_ player: AVPlayer) async {
        guard let item = player.currentItem,
              let range = item.seekableTimeRanges.last?.timeRangeValue else {
            return
        }
        let end = CMTimeAdd(range.start, range.duration)
        guard end.isNumeric, end.seconds.isFinite, end.seconds > 0 else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            player.seek(to: end, toleranceBefore: .zero, toleranceAfter: .zero) { _ in
                continuation.resume()
            }
        }
    }

    // MARK: - ضبط الإزاحة

    /// تعيين الإزاحة المطلوبة (-120...+120 ثانية) وتطبيق الفرق فوراً أثناء التشغيل.
    func setOffset(_ seconds: Double, source: OffsetSource = .manual) {
        offsetSource = source
        let clamped = min(max(seconds.rounded(), -120), 120)
        // إن كان هناك انتظار جارٍ، احسب ما تحقق منه حتى الآن قبل إلغائه.
        settlePartialWait()
        cancelWait()
        targetOffset = clamped

        guard isPlaying, hasVideo, hasAudio else {
            // أثناء الإيقاف تُحفظ الإزاحة وتُطبَّق عند التشغيل من الحافة الحية.
            return
        }
        let delayDiff = Double(audioDelayMs - videoDelayMs) / 1000.0
        let delta = (clamped + delayDiff) - appliedOffset
        if delta != 0 {
            beginWait(delta: delta)
        }
    }

    func adjustOffset(by delta: Double) {
        setOffset(targetOffset + delta)
    }

    /// بدء انتظار لتطبيق فرق إزاحة: موجب يؤخّر الصوت، وسالب يقدّمه.
    private func beginWait(delta: Double) {
        let kind: StreamKind = delta > 0 ? .audio : .video
        let duration = abs(delta)
        waitingKind = kind
        waitTotal = duration
        waitStartedAt = Date()
        waitRemaining = duration
        waitDescription = kind == .audio
            ? "إيقاف صوت التعليق مؤقتاً حتى تتقدم الصورة…"
            : "إيقاف الصورة مؤقتاً حتى يتقدم صوت التعليق…"
        player(for: kind).pause()

        waitTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 100_000_000)
                guard let self, !Task.isCancelled else { return }
                guard let started = self.waitStartedAt else { return }
                let elapsed = Date().timeIntervalSince(started)
                let remaining = self.waitTotal - elapsed
                if remaining <= 0 {
                    self.finishWait()
                    return
                }
                self.waitRemaining = remaining
            }
        }
    }

    private func finishWait() {
        guard let kind = waitingKind else { return }
        appliedOffset += kind == .audio ? waitTotal : -waitTotal
        waitingKind = nil
        waitStartedAt = nil
        waitTotal = 0
        waitRemaining = nil
        waitDescription = nil
        waitTask = nil
        if isPlaying {
            player(for: kind).play()
        }
    }

    /// احتساب الجزء المنقضي من انتظار جارٍ ضمن الإزاحة المحققة.
    private func settlePartialWait() {
        guard let kind = waitingKind, let started = waitStartedAt else { return }
        let elapsed = min(Date().timeIntervalSince(started), waitTotal)
        appliedOffset += kind == .audio ? elapsed : -elapsed
    }

    private func cancelWait() {
        waitTask?.cancel()
        waitTask = nil
        if let kind = waitingKind, isPlaying {
            player(for: kind).play()
        }
        waitingKind = nil
        waitStartedAt = nil
        waitTotal = 0
        waitRemaining = nil
        waitDescription = nil
    }

    // MARK: - قوائم M3U

    /// تحميل قائمة M3U من رابط يدخله المستخدم وتحليل قنواتها.
    func loadPlaylist(urlString: String, kind: StreamKind) {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            playlistMessage = "رابط القائمة غير صالح. الصق رابط M3U يبدأ بـ http أو https."
            return
        }
        guard !isLoadingPlaylist else { return }
        isLoadingPlaylist = true
        playlistMessage = nil
        playlistKind = kind

        Task {
            defer { isLoadingPlaylist = false }
            do {
                var request = URLRequest(url: url)
                request.timeoutInterval = 20
                let (data, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    playlistMessage = "تعذّر تحميل القائمة (رد الخادم \(http.statusCode)). تأكد من الرابط وحاول مرة أخرى."
                    return
                }
                let maxBytes = 8_000_000
                guard data.count <= maxBytes else {
                    playlistMessage = "القائمة أكبر من الحد المسموح (8 ميغابايت). جرّب قائمة أصغر."
                    return
                }
                guard let text = String(data: data, encoding: .utf8)
                        ?? String(data: data, encoding: .isoLatin1) else {
                    playlistMessage = "تعذّرت قراءة القائمة. تأكد أنها ملف M3U نصي."
                    return
                }
                let parsed = Self.parsePlaylist(text, baseURL: url)
                guard !parsed.isEmpty else {
                    playlistMessage = "لم أجد قنوات في هذه القائمة. تأكد أن الرابط لقائمة M3U فيها أسطر #EXTINF."
                    return
                }
                channels = parsed
                playlistMessage = "تم تحميل \(parsed.count) قناة. اختر قناة لتعبئة حقل \(kind == .video ? "الفيديو" : "الصوت") وتشغيلها."
            } catch {
                playlistMessage = "تعذّر تحميل القائمة. تأكد من اتصالك ومن صحة الرابط ثم حاول مرة أخرى."
            }
        }
    }

    /// تحليل نص M3U: اسم القناة ومجموعتها من #EXTINF ورابطها من السطر التالي.
    static func parsePlaylist(_ text: String, baseURL: URL) -> [Channel] {
        var result: [Channel] = []
        var pendingName: String?
        var pendingGroup: String?

        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }

            if line.hasPrefix("#EXTINF") {
                if let comma = line.lastIndex(of: ",") {
                    pendingName = String(line[line.index(after: comma)...])
                        .trimmingCharacters(in: .whitespaces)
                } else {
                    pendingName = nil
                }
                pendingGroup = attribute("group-title", in: line)
                continue
            }
            if line.hasPrefix("#") { continue }

            let resolved = URL(string: line, relativeTo: baseURL)?.absoluteString ?? line
            let name = (pendingName?.isEmpty == false) ? pendingName! : linkTitle(resolved)
            result.append(Channel(name: name, group: pendingGroup, url: resolved))
            pendingName = nil
            pendingGroup = nil
            if result.count >= 5000 { break }
        }
        return result
    }

    private static func attribute(_ name: String, in line: String) -> String? {
        guard let range = line.range(of: "\(name)=\"") else { return nil }
        let rest = line[range.upperBound...]
        guard let end = rest.firstIndex(of: "\"") else { return nil }
        let value = String(rest[..<end]).trimmingCharacters(in: .whitespaces)
        return value.isEmpty ? nil : value
    }

    // MARK: - آخر الروابط

    private func remember(link: String, kind: StreamKind) {
        switch kind {
        case .video:
            recentVideoLinks.removeAll { $0 == link }
            recentVideoLinks.insert(link, at: 0)
            recentVideoLinks = Array(recentVideoLinks.prefix(10))
            defaults.set(recentVideoLinks, forKey: Keys.recentVideo)
        case .audio:
            recentAudioLinks.removeAll { $0 == link }
            recentAudioLinks.insert(link, at: 0)
            recentAudioLinks = Array(recentAudioLinks.prefix(10))
            defaults.set(recentAudioLinks, forKey: Keys.recentAudio)
        }
    }

    func deleteRecent(link: String, kind: StreamKind) {
        switch kind {
        case .video:
            recentVideoLinks.removeAll { $0 == link }
            defaults.set(recentVideoLinks, forKey: Keys.recentVideo)
        case .audio:
            recentAudioLinks.removeAll { $0 == link }
            defaults.set(recentAudioLinks, forKey: Keys.recentAudio)
        }
    }

    func clearRecents(kind: StreamKind) {
        switch kind {
        case .video:
            recentVideoLinks = []
            defaults.removeObject(forKey: Keys.recentVideo)
        case .audio:
            recentAudioLinks = []
            defaults.removeObject(forKey: Keys.recentAudio)
        }
    }

    /// مسح آخر روابط الفيديو والصوت معاً (من إعدادات البيانات).
    func clearAllRecents() {
        clearRecents(kind: .video)
        clearRecents(kind: .audio)
    }

    /// مسح القنوات المفضلة والحديثة (من إعدادات البيانات).
    func clearFavoritesAndRecents() {
        setFavoriteChannels([])
        setRecentChannels([])
        defaults.removeObject(forKey: Keys.favorites)
        defaults.removeObject(forKey: Keys.recentChannels)
    }

    /// حذف كل القنوات المدمجة المحفوظة (من إعدادات البيانات).
    func deleteAllSetups() {
        setups = []
        defaults.removeObject(forKey: Keys.setups)
    }

    // MARK: - إعدادات المباريات المحفوظة

    /// حفظ «قناة مدمجة»: مصدرا الفيديو والصوت الحاليان وتأخير كل منهما
    /// وإزاحة المزامنة. الاسم اختياري؛ إن تُرك فارغاً وُلّد من اسمي القناتين.
    /// قنوات الاشتراك تُحفظ بمعرّفها واسمها فقط، لا برابطها الكامل.
    @discardableResult
    func saveMergedChannel(id: UUID? = nil, name: String,
                           videoURL: String, audioURL: String,
                           videoDelayMs: Int, audioDelayMs: Int) -> Bool {
        let videoRef = selectedVideoRef
        let audioRef = selectedAudioRef
        let video = videoURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let audio = audioURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasVideoSource = videoRef != nil || !video.isEmpty
        let hasAudioSource = useInternalAudio || audioRef != nil || !audio.isEmpty
        guard hasVideoSource, hasAudioSource else {
            statusMessage = "للحفظ: اختر قناة صورة وقناة صوت أولاً، أو فعّل مسار صوت داخلياً، أو ضع رابطيهما المباشرين."
            return false
        }
        var trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedName.isEmpty {
            let videoLabel = videoRef?.channelName ?? videoName
            let audioLabel = useInternalAudio
                ? "صوت داخلي"
                : (audioRef?.channelName ?? audioName)
            trimmedName = "\(videoLabel.isEmpty ? "صورة" : videoLabel) + \(audioLabel.isEmpty ? "صوت" : audioLabel)"
        }
        let setup = MatchSetup(
            id: id ?? UUID(),
            name: trimmedName,
            videoURL: videoRef == nil ? video : "",
            audioURL: audioRef == nil ? audio : "",
            offsetSeconds: targetOffset,
            videoRef: videoRef,
            audioRef: audioRef,
            videoDelayMs: videoDelayMs,
            audioDelayMs: audioDelayMs,
            useInternalAudio: useInternalAudio,
            internalAudioLanguage: internalAudioTracks
                .first(where: { $0.id == selectedInternalAudioTrackId })?.languageCode
        )
        if let id, let index = setups.firstIndex(where: { $0.id == id }) {
            setups[index] = setup
        } else {
            setups.removeAll { $0.name == trimmedName }
            setups.insert(setup, at: 0)
        }
        persistSetups()
        statusMessage = "تم حفظ القناة المدمجة «\(trimmedName)»."
        return true
    }

    func deleteSetup(_ setup: MatchSetup) {
        setups.removeAll { $0.id == setup.id }
        persistSetups()
    }

    /// استعادة قناة مدمجة: حلّ مصدريها وتحميلهما وتطبيق التأخير والإزاحة.
    func applySetup(_ setup: MatchSetup) {
        cancelWait()
        targetOffset = min(max(setup.offsetSeconds.rounded(), -120), 120)
        offsetSource = .manual
        videoDelayMs = setup.effectiveVideoDelayMs
        audioDelayMs = setup.effectiveAudioDelayMs
        appliedOffset = 0
        preferredInternalAudioLanguage = setup.internalAudioLanguage
        setSelectedRef(nil, kind: .video)
        setSelectedRef(nil, kind: .audio)
        useInternalAudio = setup.useInternalAudio == true
        Task {
            let videoOK = await loadRef(setup.videoRef, fallbackURL: setup.videoURL, kind: .video)
            guard videoOK else { return }
            if setup.useInternalAudio == true {
                // الصوت من داخل قناة الفيديو: اتصال واحد ولا بث صوت ثانٍ.
                closeStream(kind: .audio)
                applyVolumes()
                // امنح فحص مسارات الصوت فرصة الاكتمال قبل التشغيل.
                for _ in 0..<30 where internalAudioTracks.isEmpty {
                    try? await Task.sleep(nanoseconds: 100_000_000)
                }
                if internalAudioTracks.isEmpty {
                    useInternalAudio = false
                    connectionMessage = "هذه القناة المدمجة محفوظة بصوت داخلي، لكن قناة الفيديو الحالية لا تعرض مسارات صوت متعددة الآن. اختر صوتاً خارجياً، ويُفضَّل من مصدر آخر."
                    return
                }
                enableInternalAudio()
                isPlaying = true
                await syncToLiveEdgeAndApplyOffset()
                return
            }
            let audioOK = await loadRef(setup.audioRef, fallbackURL: setup.audioURL, kind: .audio)
            if audioOK {
                // حارس الاتصال الواحد داخل load قد أجّل تحميل الصوت للتحذير؛
                // عندها لا نبدأ التشغيل حتى يؤكد المستخدم.
                guard guardSingleConnection(pending: { [weak self] in self?.play() }) else { return }
                isPlaying = true
                await syncToLiveEdgeAndApplyOffset()
            }
        }
    }

    private func persistSetups() {
        if let data = try? JSONEncoder().encode(setups) {
            defaults.set(data, forKey: Keys.setups)
        }
    }
}
