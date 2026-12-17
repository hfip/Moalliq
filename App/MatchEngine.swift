import AVFoundation
import Foundation
import UIKit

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
    /// محركا الصورة والصوت منفصلان من الإعدادات؛ الافتراضي آبل.
    @Published private(set) var videoEngineKind: PlaybackEngineKind = .apple
    @Published private(set) var audioEngineKind: PlaybackEngineKind = .apple
    /// مشغّلا VLC يُبنيان كسولاً عند أول اختيار VLC فقط.
    private var vlcVideoPlayer: VLCStreamPlayer?
    private var vlcAudioPlayer: VLCStreamPlayer?
    private var videoLoaded = false
    private var audioLoaded = false

    func engineKind(for kind: StreamKind) -> PlaybackEngineKind {
        kind == .video ? videoEngineKind : audioEngineKind
    }
    func vlcPlayer(for kind: StreamKind, create: Bool = false) -> VLCStreamPlayer? {
        switch kind {
        case .video:
            if vlcVideoPlayer == nil, create {
                vlcVideoPlayer = makeVLCPlayer(kind: .video)
            }
            return vlcVideoPlayer
        case .audio:
            if vlcAudioPlayer == nil, create {
                vlcAudioPlayer = makeVLCPlayer(kind: .audio)
            }
            return vlcAudioPlayer
        }
    }
    private func makeVLCPlayer(kind: StreamKind) -> VLCStreamPlayer {
        let stream = VLCStreamPlayer()
        stream.onReady = { [weak self] in self?.handleVLCReady(kind: kind) }
        stream.onFailure = { [weak self] in self?.handleVLCFailure(kind: kind) }
        stream.onBuffering = { [weak self] in
            guard let self else { return }
            ProblemLog.shared.log("تشغيل", "بدأ تخزين VLC المؤقت لطرف \(kind == .video ? "الصورة" : "الصوت")")
            if (kind == .video ? self.videoState : self.audioState) == .loading {
                self.setAttemptText("VLC يخزّن مؤقتاً…", kind: kind)
            }
        }
        return stream
    }
    /// تغيير محرك طرف من الإعدادات: يُحفظ ويعيد تحميل ذلك الطرف فقط.
    func setEngineKind(_ engine: PlaybackEngineKind, for kind: StreamKind) {
        guard engineKind(for: kind) != engine else { return }
        if kind == .video {
            videoEngineKind = engine
            defaults.set(engine.rawValue, forKey: Keys.videoEngine)
            if engine == .vlc, useInternalAudio {
                useInternalAudio = false
                connectionMessage = "مسارات الصوت الداخلية متاحة مع مشغّل آبل للصورة فقط؛ اختر صوتاً خارجياً أو عد بالصورة لمشغّل آبل."
            }
        } else {
            audioEngineKind = engine
            defaults.set(engine.rawValue, forKey: Keys.audioEngine)
        }
        ProblemLog.shared.log("محركات", "محرك \(kind == .video ? "الصورة" : "الصوت") صار \(engine.title)")
        statusMessage = "محرك \(kind == .video ? "الصورة" : "الصوت"): \(engine.title)."
        if var context = context(for: kind), !context.candidates.isEmpty {
            context.index = 0
            setContext(context, kind: kind)
            startAttempt(kind: kind)
            if isPlaying, waitingKind != kind { playSide(kind) }
        }
        applyVolumes()
        cloudSyncLocalChanged()
    }
    func playSide(_ kind: StreamKind) {
        if engineKind(for: kind) == .vlc {
            vlcPlayer(for: kind)?.play()
        } else {
            player(for: kind).play()
        }
    }
    func pauseSide(_ kind: StreamKind) {
        if engineKind(for: kind) == .vlc {
            vlcPlayer(for: kind)?.pause()
        } else {
            player(for: kind).pause()
        }
    }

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
            // المنزلق ينشر عشرات القيم أثناء السحب؛ الصوت يطبق فوراً
            // لكن كتابة الإعدادات تُؤجل حتى تستقر القيمة.
            scheduleVolumePersist()
            applyVolumes()
        }
    }
    /// كتم صوت القناة الأصلي صراحة من صفحة المشغّل؛ يُحفظ ويُطبَّق فوراً.
    @Published private(set) var isOriginalMuted = true {
        didSet {
            defaults.set(isOriginalMuted, forKey: Keys.originalMuted)
            applyVolumes()
            cloudSyncLocalChanged()
        }
    }
    /// آخر مستوى غير صفري لاستعادته عند إلغاء الكتم.
    private var lastOriginalVolume: Double = 0.35
    @Published var commentaryVolume: Double = 1 {
        didSet {
            scheduleVolumePersist()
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
            cloudSyncLocalChanged()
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
    /// معرّفات المفضلة لمطابقة O(1) في صفوف القنوات بدل مسح القائمة لكل صف.
    private(set) var favoriteChannelIds: Set<String> = []
    /// عدّادا تغيّر يسمحان للواجهة بإعادة حساب القوائم المفلترة عند
    /// تغيّر البيانات فقط، لا عند كل إعادة رسم.
    @Published private(set) var channelsRevision = 0
    @Published private(set) var matchesRevision = 0
    @Published private(set) var recentChannels: [SavedChannel] = []
    @Published private(set) var selectedVideoRef: ChannelRef?
    @Published private(set) var selectedAudioRef: ChannelRef?

    /// هل بث الفيديو يحمل صورة فعلاً؟ يُكشف من مسارات العنصر وحجم
    /// العرض، حتى لا تبدو منطقة الفيديو سوداء صامتة إن كان البث صوتياً فقط.
    @Published private(set) var videoHasPicture = false
    @Published private(set) var videoIsAudioOnly = false

    /// اشتراكان صريحان: مصدر افتراضي للصورة وآخر للصوت، محفوظان.
    /// صورة من اشتراك وصوت من اشتراك ثانٍ = اتصال واحد في كل اشتراك،
    /// وهو حل حد البث الواحد دون تحذير أو حظر.
    @Published private(set) var defaultVideoSourceId: UUID?
    @Published private(set) var defaultAudioSourceId: UUID?

    // مسارات الصوت الداخلية في قناة الفيديو ووضع الاتصال الواحد
    @Published private(set) var internalAudioTracks: [InternalAudioTrack] = []
    @Published private(set) var selectedInternalAudioTrackId: Int?
    @Published private(set) var useInternalAudio = false
    @Published var singleConnectionMode = true {
        didSet { defaults.set(singleConnectionMode, forKey: Keys.singleConnection); cloudSyncLocalChanged() }
    }
    @Published var connectionWarning: ConnectionWarning?
    @Published var connectionMessage: String?

    // مباريات اليوم من دليل البرامج EPG
    @Published private(set) var matches: [MatchEvent] = []
    @Published private(set) var isLoadingMatches = false
    @Published var matchesMessage: String?
    @Published var showAllProgrammes = false {
        didSet { defaults.set(showAllProgrammes, forKey: Keys.showAllProgrammes); cloudSyncLocalChanged() }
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
    /// مكتبات صوتيات مستوردة من ملفات الجهاز أو روابط المستخدم.
    @Published var audioLibraries: [AudioFileLibrary] = []
    @Published var audioFileMessage: String?
    @Published var isImportingAudioFile = false
    /// اسم مكتبة الصوتيات التي جاء منها الصوت الحالي، لعرض مصدره.
    @Published private(set) var selectedAudioLibraryName: String?
    /// هل توكن صوتيات المستخدم محفوظ في Keychain؟ القيمة لا تُعرض أبداً.
    @Published private(set) var hasAudioToken = false
    /// اسم معامل التوكن في روابط الصوتيات، افتراضياً token.
    @Published private(set) var audioTokenParameterName = "token"

    /// مزامنة iCloud بين آيفون وApple TV (انظر CloudSync.swift).
    @Published var cloudSyncEnabled = true {
        didSet {
            if cloudSyncReady, !applyingCloudSnapshot {
                handleCloudSyncToggle()
            }
        }
    }
    @Published private(set) var cloudSyncStatus = "مزامنة iCloud لم تبدأ بعد."
    @Published private(set) var cloudLastSyncAt: Date?
    @Published private(set) var isCloudSyncing = false
    var cloudSyncReady = false
    var applyingCloudSnapshot = false
    var cloudSyncTask: Task<Void, Never>?
    var cloudObserverToken: NSObjectProtocol?
    private(set) var cloudTombstones: [String: Date] = [:]
    private(set) var cloudLocalUpdatedAt: Date?

    @Published private(set) var recentVideoLinks: [String] = []
    @Published private(set) var recentAudioLinks: [String] = []
    @Published private(set) var setups: [MatchSetup] = []

    private var videoURL: URL?
    private var audioURL: URL?
    /// سياق تحميل كل طرف: بدائل الرابط المرتبة واسم القناة، لإعادة
    /// المحاولة والبدائل دون حفظ رابط يحتوي كلمة مرور في أي مكان دائم.
    private struct LoadContext {
        var candidates: [URL]
        var originalURL: URL
        var index: Int = 0
        var name: String
        var generation: Int = 0
        /// نوع محتوى معلن عند استيراد صوت مفرد، تلميح للمشغّل مع
        /// رابط بلا امتداد. يُستخدم مع الرابط الأصلي الدقيق فقط.
        var mimeType: String?
        /// صوت من ملف صوتيات مستورد: فشله قد يعني توكناً مرفوضاً.
        var isImportedAudio = false
        /// عدد محاولات VLC لهذا التحميل؛ مهلة أولى تُعاد مرة واحدة.
        var vlcAttempt = 0
    }
    private var videoContext: LoadContext?
    private var audioContext: LoadContext?
    private var videoTimeoutTask: Task<Void, Never>?
    private var audioTimeoutTask: Task<Void, Never>?
    /// وصف محاولة التشغيل الجارية كما يظهر في المشغّل.
    @Published private(set) var videoAttemptText: String?
    @Published private(set) var audioAttemptText: String?
    private var wasPlayingBeforeInterruption = false
    private var enteredBackgroundWhilePlaying = false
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
    /// مزامنة تبديل صوت تنتظر جاهزية الصوت الجديد؛ الصورة تستمر
    /// أثناء التحميل ولا تُوقف إلا بعد الجاهزية لضبط إزاحة مقصود.
    private var pendingAudioSwitchSync = false
    private var waitTask: Task<Void, Never>?
    private var waitingKind: StreamKind?
    private var waitStartedAt: Date?
    private var waitTotal: Double = 0

    private var videoStatusObservation: NSKeyValueObservation?
    private var audioStatusObservation: NSKeyValueObservation?
    private var videoFailureToken: NSObjectProtocol?
    private var audioFailureToken: NSObjectProtocol?
    private weak var inspectedVideoItem: AVPlayerItem?
    private weak var pictureCheckedItem: AVPlayerItem?
    private var presentationSizeObservation: NSKeyValueObservation?
    private var volumePersistTask: Task<Void, Never>?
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
        static let originalMuted = "moalliq.originalMuted"
        static let defaultVideoSource = "moalliq.defaultVideoSourceId"
        static let defaultAudioSource = "moalliq.defaultAudioSourceId"
        static let videoEngine = "moalliq.videoEngineKind"
        static let audioEngine = "moalliq.audioEngineKind"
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
        // إقلاع آمن: لا قراءة ملفات ولا Keychain ولا تفعيل جلسة صوت
        // قبل أول واجهة. البيانات المحفوظة تُقرأ بفك متسامح ومحدود،
        // ومكتبات الصوتيات والتوكن بعد ظهور الواجهة مباشرة.
        videoPlayer.automaticallyWaitsToMinimizeStalling = true
        audioPlayer.automaticallyWaitsToMinimizeStalling = true
        videoPlayer.volume = 0
        audioPlayer.volume = 1
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        loadSavedState()
        applyVolumes()
        observeAudioSessionAndLifecycle()
        if autoRecheckEnabled {
            startAutoRecheck()
        }
        Task { @MainActor [weak self] in
            // بعد أول إطار: قراءة ملف المكتبات وKeychain لا تعيق الفتح،
            // وأي مكتبة أُضيفت في اللحظة الأولى تُدمج ولا تُستبدل.
            guard let self else { return }
            let loaded = AudioLibraryStore.load()
            let existingIds = Set(self.audioLibraries.map { $0.id })
            self.audioLibraries += loaded.filter { !existingIds.contains($0.id) }
            self.hasAudioToken = AudioTokenStore.load() != nil
            self.cloudSyncReady = true
            self.startCloudSyncIfEnabled()
        }
    }

    /// قراءة كل البيانات المحفوظة بتوافق رجعي: عنصر تالف يُتخطى،
    /// والقيم غير المنتهية أو الضخمة تُقصّ، والأسوأ قيم افتراضية.
    private func loadSavedState() {
        recentVideoLinks = Array((defaults.stringArray(forKey: Keys.recentVideo) ?? [])
            .filter { !$0.isEmpty }.prefix(10))
        recentAudioLinks = Array((defaults.stringArray(forKey: Keys.recentAudio) ?? [])
            .filter { !$0.isEmpty }.prefix(10))
        setups = Self.decodeSaved([MatchSetup].self, key: Keys.setups,
                                  defaults: defaults, limit: 200)
        sources = Self.decodeSaved([IPTVSource].self, key: Keys.sources,
                                   defaults: defaults, limit: 100)
        favoriteChannels = Self.decodeSaved([SavedChannel].self, key: Keys.favorites,
                                            defaults: defaults, limit: 2000)
            .filter { !$0.channelKey.isEmpty }
        favoriteChannelIds = Set(favoriteChannels.map { $0.id })
        recentChannels = Self.decodeSaved([SavedChannel].self, key: Keys.recentChannels,
                                          defaults: defaults, limit: 100)
            .filter { !$0.channelKey.isEmpty }
        // معرّفات مكررة من بيانات قديمة تربك قوائم SwiftUI؛ جدّدها.
        var seenSourceIds: Set<UUID> = []
        sources = sources.map { source in
            var source = source
            if seenSourceIds.contains(source.id) { source.id = UUID() }
            seenSourceIds.insert(source.id)
            return source
        }
        var seenSetupIds: Set<UUID> = []
        setups = setups.map { setup in
            var setup = setup
            if seenSetupIds.contains(setup.id) { setup.id = UUID() }
            seenSetupIds.insert(setup.id)
            return setup
        }
        singleConnectionMode = defaults.object(forKey: Keys.singleConnection) == nil
            ? true
            : defaults.bool(forKey: Keys.singleConnection)
        autoRecheckEnabled = defaults.bool(forKey: Keys.autoRecheck)
        originalVolume = Self.savedVolume(defaults, key: Keys.originalVolume, fallback: 0)
        commentaryVolume = Self.savedVolume(defaults, key: Keys.commentaryVolume, fallback: 1)
        showAllProgrammes = defaults.bool(forKey: Keys.showAllProgrammes)
        isOriginalMuted = defaults.object(forKey: Keys.originalMuted) == nil
            ? originalVolume == 0
            : defaults.bool(forKey: Keys.originalMuted)
        if originalVolume > 0 { lastOriginalVolume = originalVolume }
        defaultVideoSourceId = defaults.string(forKey: Keys.defaultVideoSource)
            .flatMap(UUID.init(uuidString:))
        defaultAudioSourceId = defaults.string(forKey: Keys.defaultAudioSource)
            .flatMap(UUID.init(uuidString:))
        videoEngineKind = PlaybackEngineKind(
            rawValue: defaults.string(forKey: Keys.videoEngine) ?? "") ?? .apple
        audioEngineKind = PlaybackEngineKind(
            rawValue: defaults.string(forKey: Keys.audioEngine) ?? "") ?? .apple
        cloudSyncEnabled = defaults.object(forKey: "moalliq.cloudSyncEnabled") == nil
            ? true
            : defaults.bool(forKey: "moalliq.cloudSyncEnabled")
        if defaults.object(forKey: "moalliq.cloudLastSyncAt") != nil {
            cloudLastSyncAt = Date(timeIntervalSince1970:
                defaults.double(forKey: "moalliq.cloudLastSyncAt"))
        }
        if defaults.object(forKey: "moalliq.cloudLocalUpdatedAt") != nil {
            cloudLocalUpdatedAt = Date(timeIntervalSince1970:
                defaults.double(forKey: "moalliq.cloudLocalUpdatedAt"))
        }
        if let data = defaults.data(forKey: "moalliq.cloudTombstones"),
           data.count <= 200_000,
           let decoded = try? JSONDecoder().decode([String: Date].self, from: data) {
            cloudTombstones = decoded
        }
        if let savedParameter = defaults.string(
            forKey: "moalliq.audioTokenParameterName"),
           !savedParameter.isEmpty, savedParameter.count <= 64 {
            audioTokenParameterName = savedParameter
        }
    }

    private static func decodeSaved<Value: Decodable>(
        _ type: [Value].Type, key: String,
        defaults: UserDefaults, limit: Int
    ) -> [Value] {
        guard let data = defaults.data(forKey: key),
              data.count <= 5_000_000,
              let decoded = try? JSONDecoder().decode(
                [LossyDecodable<Value>].self, from: data) else {
            return []
        }
        return Array(decoded.compactMap { $0.value }.prefix(limit))
    }

    private static func savedVolume(_ defaults: UserDefaults,
                                    key: String, fallback: Double) -> Double {
        guard defaults.object(forKey: key) != nil else { return fallback }
        let value = defaults.double(forKey: key)
        return value.isFinite ? min(max(value, 0), 1) : fallback
    }

    // مساعدات حالة للامتدادات (المصادر والمزامنة التلقائية)
    func setSources(_ value: [IPTVSource]) { sources = value }
    func setChannels(_ value: [SourceChannel], for sourceId: UUID) {
        channelsBySource[sourceId] = value
        channelsRevision += 1
    }
    func setCategories(_ value: [XtreamCategory], for sourceId: UUID) { categoriesBySource[sourceId] = value }
    func setAccountSummary(_ value: String?, for sourceId: UUID) { accountSummaryBySource[sourceId] = value }
    func setLoadingSourceId(_ value: UUID?) { loadingSourceId = value }
    func setFavoriteChannels(_ value: [SavedChannel]) {
        favoriteChannels = value
        favoriteChannelIds = Set(value.map { $0.id })
    }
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
    /// مصدر الصورة الافتراضي: المعيّن إن وُجد، وإلا أول مصدر.
    var defaultVideoSource: IPTVSource? {
        sources.first(where: { $0.id == defaultVideoSourceId }) ?? sources.first
    }
    /// مصدر الصوت الافتراضي: المعيّن إن وُجد، وإلا مصدر مختلف عن
    /// مصدر الصورة إن توفر، وإلا الأول.
    var defaultAudioSource: IPTVSource? {
        if let assigned = sources.first(where: { $0.id == defaultAudioSourceId }) {
            return assigned
        }
        return sources.first(where: { $0.id != defaultVideoSource?.id }) ?? sources.first
    }
    func setDefaultSource(_ sourceId: UUID?, kind: StreamKind) {
        switch kind {
        case .video:
            defaultVideoSourceId = sourceId
            defaults.set(sourceId?.uuidString, forKey: Keys.defaultVideoSource)
        case .audio:
            defaultAudioSourceId = sourceId
            defaults.set(sourceId?.uuidString, forKey: Keys.defaultAudioSource)
        }
        cloudSyncLocalChanged()
    }
    /// دور المصدر كما يظهر للمستخدم في الإعدادات والقوائم.
    func sourceRoleText(_ source: IPTVSource) -> String? {
        let isVideo = defaultVideoSource?.id == source.id
        let isAudio = defaultAudioSource?.id == source.id
        switch (isVideo, isAudio) {
        case (true, true): return "مصدر الصورة والصوت الافتراضي"
        case (true, false): return "مصدر الصورة الافتراضي"
        case (false, true): return "مصدر الصوت الافتراضي"
        case (false, false): return nil
        }
    }
    func sourceName(forSourceId sourceId: UUID?) -> String? {
        guard let sourceId else { return nil }
        return sources.first(where: { $0.id == sourceId })?.name
    }
    /// اسم مصدر الاختيار الحالي لطرف، لعرض «الصورة من كذا، الصوت من كذا».
    func selectionSourceName(kind: StreamKind) -> String {
        if kind == .audio, useInternalAudio {
            return "مسار داخلي في قناة الفيديو"
        }
        let ref = kind == .video ? selectedVideoRef : selectedAudioRef
        if let name = sourceName(forSourceId: ref?.sourceId) { return name }
        if kind == .audio, let selectedAudioLibraryName {
            return selectedAudioLibraryName
        }
        let has = kind == .video ? hasVideo : hasAudio
        return has ? "رابط مباشر" : "لم يُختر بعد"
    }
    var selectionsFromDifferentSources: Bool {
        guard let video = selectedVideoRef?.sourceId,
              let audio = selectedAudioRef?.sourceId else { return false }
        return video != audio
    }
    func setMatches(_ value: [MatchEvent]) {
        matches = value
        matchesRevision += 1
    }
    func setIsLoadingMatches(_ value: Bool) { isLoadingMatches = value }
    func setMatchesSourceId(_ value: UUID?) { matchesSourceId = value }
    func setCurrentMatch(_ value: MatchEvent?) { currentMatch = value }
    func setSelectedAudioLibraryName(_ value: String?) { selectedAudioLibraryName = value }
    func setHasAudioToken(_ value: Bool) { hasAudioToken = value }
    func setAudioTokenParameterNameValue(_ value: String) { audioTokenParameterName = value }
    func setOffsetSource(_ value: OffsetSource) { offsetSource = value }
    func setCloudSyncStatus(_ value: String) { cloudSyncStatus = value }
    func setCloudLastSyncAt(_ value: Date?) { cloudLastSyncAt = value }
    func setIsCloudSyncing(_ value: Bool) { isCloudSyncing = value }
    func setCloudTombstones(_ value: [String: Date]) { cloudTombstones = value }
    func setCloudLocalUpdatedAt(_ value: Date?) { cloudLocalUpdatedAt = value }
    func setLastOriginalVolume(_ value: Double) { lastOriginalVolume = value }
    func setOriginalMutedFromCloud(_ value: Bool) { isOriginalMuted = value }
    /// تطبيق محرك من لقطة iCloud دون إعادة تحميل بث جارٍ؛ يسري
    /// على التحميل التالي حتى لا تنقطع المشاهدة بسبب مزامنة.
    func setEngineKindFromCloud(_ raw: String, kind: StreamKind) {
        guard let engine = PlaybackEngineKind(rawValue: raw) else { return }
        if kind == .video {
            videoEngineKind = engine
            defaults.set(engine.rawValue, forKey: Keys.videoEngine)
        } else {
            audioEngineKind = engine
            defaults.set(engine.rawValue, forKey: Keys.audioEngine)
        }
    }

    /// بعد تبديل الصوت أثناء المشاهدة: إعادة تطبيق الإزاحة على الصوت الجديد
    /// دون إيقاف الصورة. الصوت الجديد يبدأ من الحافة الحية، فيُنتظر الفرق.
    func reapplyOffsetAfterAudioSwitch() {
        ProblemLog.shared.log("مزامنة", "إعادة مزامنة بعد تبديل الصوت، إزاحة مستهدفة \(safeRoundedInt(targetOffset, limit: 120)) ثانية")
        guard isPlaying, hasVideo, hasAudio, !useInternalAudio else {
            pendingAudioSwitchSync = false
            return
        }
        settlePartialWait()
        // إلغاء أي انتظار سابق يعيد تشغيل الطرف المنتظر فوراً؛
        // الصورة لا تبقى موقوفة أثناء تحميل الصوت الجديد.
        cancelWait()
        appliedOffset = 0
        if isPlaying, videoState == .ready {
            playSide(.video)
        }
        guard audioState == .ready, videoState == .ready else {
            pendingAudioSwitchSync = true
            ProblemLog.shared.log("مزامنة", "تأجيل ضبط الإزاحة حتى جاهزية الصوت الجديد؛ الصورة مستمرة")
            return
        }
        applyOffsetAfterAudioSwitchReady()
    }

    private func applyOffsetAfterAudioSwitchReady() {
        guard isPlaying, hasVideo, hasAudio, !useInternalAudio,
              audioState == .ready, videoState == .ready else {
            pendingAudioSwitchSync = isPlaying && hasVideo && hasAudio && !useInternalAudio
            return
        }
        pendingAudioSwitchSync = false
        let effective = targetOffset + Double(audioDelayMs - videoDelayMs) / 1000.0
        if effective != 0 {
            beginWait(delta: effective)
        }
    }

    /// عند جاهزية الصوت الجديد تُطبق الإزاحة المعلقة فقط عندها،
    /// فلا تُوقف الصورة طوال مدة تحميل الصوت أو مهلته.
    private func audioBecameReady() {
        if pendingAudioSwitchSync {
            applyOffsetAfterAudioSwitchReady()
        }
    }

    /// فشل الصوت لا يوقف الصورة: ألغِ انتظار الإزاحة وأعد تشغيلها
    /// إن لم يكن إيقافها مقصوداً لضبط إزاحة آخر جارٍ.
    private func audioFailedKeepPicturePlaying() {
        pendingAudioSwitchSync = false
        if waitingKind == .video {
            cancelWait()
        }
        if isPlaying, hasVideo, videoState == .ready, waitingKind != .video {
            playSide(.video)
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
        presentationSizeObservation?.invalidate()
        if let videoFailureToken {
            NotificationCenter.default.removeObserver(videoFailureToken)
        }
        if let audioFailureToken {
            NotificationCenter.default.removeObserver(audioFailureToken)
        }
        for token in notificationTokens {
            NotificationCenter.default.removeObserver(token)
        }
        if let cloudObserverToken {
            NotificationCenter.default.removeObserver(cloudObserverToken)
        }
    }

    var hasVideo: Bool { videoURL != nil }
    /// صوت خارجي فعّال؛ في وضع الصوت الداخلي لا يوجد مشغّل صوت ثانٍ.
    var hasAudio: Bool { audioURL != nil && !useInternalAudio }
    var hasAnyStream: Bool { hasVideo || hasAudio }

    func applyVolumes() {
        let original = isOriginalMuted ? 0 : originalVolume
        let videoVolume = min(max(useInternalAudio ? commentaryVolume : original, 0), 1)
        let audioVolume = min(max(commentaryVolume, 0), 1)
        videoPlayer.volume = Float(videoVolume)
        audioPlayer.volume = Float(audioVolume)
        vlcVideoPlayer?.setVolume(videoVolume)
        vlcAudioPlayer?.setVolume(audioVolume)
    }

    /// حفظ مستويي الصوت بعد استقرار المنزلق، لا مع كل خطوة سحب.
    private func scheduleVolumePersist() {
        guard !applyingCloudSnapshot else { return }
        volumePersistTask?.cancel()
        volumePersistTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard let self, !Task.isCancelled else { return }
            self.defaults.set(self.originalVolume, forKey: Keys.originalVolume)
            self.defaults.set(self.commentaryVolume, forKey: Keys.commentaryVolume)
            self.cloudSyncLocalChanged()
        }
    }

    /// كتم/إلغاء كتم صوت القناة الأصلي من المشغّل، مع استعادة آخر مستوى.
    func setOriginalMuted(_ muted: Bool) {
        if muted {
            if originalVolume > 0 { lastOriginalVolume = originalVolume }
            isOriginalMuted = true
        } else {
            if originalVolume == 0 { originalVolume = lastOriginalVolume }
            isOriginalMuted = false
        }
        applyVolumes()
    }

    /// تعيين مستوى صوت القناة من منزلق المشغّل/الإعدادات؛ رفع المستوى
    /// فوق الصفر يلغي الكتم، وخفضه للصفر يفعّله.
    func setOriginalVolume(_ value: Double) {
        let clamped = min(max(value, 0), 1)
        originalVolume = clamped
        if clamped > 0 {
            lastOriginalVolume = clamped
            if isOriginalMuted { isOriginalMuted = false }
        } else if !isOriginalMuted {
            isOriginalMuted = true
        }
        applyVolumes()
    }

    // MARK: - الخلفية ومقاطعات الصوت

    private func observeAudioSessionAndLifecycle() {
        let center = NotificationCenter.default
        notificationTokens.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            let typeValue = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsValue = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            Task { @MainActor [weak self] in
                guard let self, let typeValue,
                      let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
                switch type {
                case .began:
                    self.wasPlayingBeforeInterruption = self.isPlaying
                    if self.isPlaying {
                        self.pauseSide(.video)
                        self.pauseSide(.audio)
                    }
                case .ended:
                    let shouldResume = AVAudioSession.InterruptionOptions(rawValue: optionsValue)
                        .contains(.shouldResume)
                    if shouldResume, self.wasPlayingBeforeInterruption, self.isPlaying {
                        try? AVAudioSession.sharedInstance().setActive(true)
                        self.statusMessage = "انتهت المقاطعة؛ أعيد المزامنة من البث المباشر."
                        Task { await self.syncToLiveEdgeAndApplyOffset() }
                    }
                    self.wasPlayingBeforeInterruption = false
                @unknown default:
                    break
                }
            }
        })
        notificationTokens.append(center.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.enteredBackgroundWhilePlaying = self?.isPlaying == true
            }
        })
        notificationTokens.append(center.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.enteredBackgroundWhilePlaying else { return }
                self.enteredBackgroundWhilePlaying = false
                guard self.isPlaying, self.hasAnyStream else { return }
                try? AVAudioSession.sharedInstance().setActive(true)
                self.statusMessage = "عدت من الخلفية؛ أعيد المزامنة من البث المباشر."
                Task { await self.syncToLiveEdgeAndApplyOffset() }
            }
        })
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
        if hasVideo, hasAudio, selectionsFromDifferentSources {
            return "اشتراكان: اتصال واحد في كل اشتراك"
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
        if hasVideo, hasAudio, selectionsFromDifferentSources {
            return "الصورة من «\(selectionSourceName(kind: .video))» والصوت من «\(selectionSourceName(kind: .audio))»: اتصال واحد في كل اشتراك، فلا تحذير ولا حظر، وهذا حل حد البث الواحد."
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
              connectionConfirmed: Bool = false, sourceLabel: String? = nil,
              preferExactURL: Bool = false, mimeType: String? = nil,
              autoplay: Bool = false,
              afterLoad: (() -> Void)? = nil) -> Bool {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" || scheme == "file" else {
            ProblemLog.shared.log("تشغيل", "رابط بث غير صالح الصيغة لطرف \(kind == .video ? "الصورة" : "الصوت")")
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
                                       connectionConfirmed: true,
                                       sourceLabel: sourceLabel,
                                       preferExactURL: preferExactURL,
                                       mimeType: mimeType,
                                       autoplay: autoplay,
                                       afterLoad: afterLoad)
                    }
                    return false
                }
            }
        }

        statusMessage = nil
        setSelectedRef(ref, kind: kind)
        if kind == .audio {
            selectedAudioLibraryName = sourceLabel
            // اختيار صوت خارجي صراحة يلغي وضع الصوت الداخلي.
            useInternalAudio = false
        }

        // بدائل صيغة الرابط: بعض القنوات تعمل عند المزوّد ولا تعمل في
        // AVPlayer بصيغة واحدة؛ نجرب .m3u8 ثم بلا امتداد ثم .ts عند الفشل.
        // صوت مستورد من ملف/رابط مفرد: الرابط الأصلي الدقيق أولاً
        // دون أي تعديل امتداد، خاصة إن حمل استعلام توكن أو مسار بث
        // بلا امتداد؛ البدائل بعده فقط وتحفظ الاستعلام كما هو.
        let candidates = preferExactURL
            ? Self.exactFirstCandidates(for: url)
            : Self.streamCandidates(for: url)
        let displayName = name ?? linkTitle(trimmed)
        switch kind {
        case .video:
            videoURL = candidates.first ?? url
            videoName = displayName
            videoContext = LoadContext(candidates: candidates, originalURL: url, name: displayName, mimeType: mimeType)
            internalAudioTracks = []
            selectedInternalAudioTrackId = nil
            internalAudioGroup = nil
            internalAudioOptions = []
            videoHasPicture = false
            videoIsAudioOnly = false
            if rememberLink { remember(link: trimmed, kind: .video) }
        case .audio:
            audioURL = candidates.first ?? url
            audioName = displayName
            audioContext = LoadContext(candidates: candidates, originalURL: url, name: displayName, mimeType: mimeType, isImportedAudio: sourceLabel != nil)
            if rememberLink { remember(link: trimmed, kind: .audio) }
        }
        ProblemLog.shared.log(
            "تشغيل",
            "تحميل \(kind == .video ? "الصورة" : "الصوت") بمحرك \(engineKind(for: kind).title) من مضيف \(ProblemLog.hostOnly(url))، بدائل الصيغة \(candidates.count)")
        if autoplay {
            // اختيار قناة الصورة يعني تشغيلها مباشرة دون زر تشغيل.
            isPlaying = true
            ProblemLog.shared.log("تشغيل", "تشغيل تلقائي عند اختيار قناة الصورة")
        }
        startAttempt(kind: kind, forcePlay: autoplay)
        applyVolumes()
        afterLoad?()
        return true
    }

    /// بدائل رابط بث مرتبة لAVPlayer. لقنوات Xtream/M3U بصيغة
    /// /live/المستخدم/كلمة المرور/المعرف: .m3u8 أولاً (HLS، الأصلح
    /// لAVPlayer)، ثم بلا امتداد، ثم .ts أخيراً (غالباً MPEG-TS خام لا
    /// يدعمه AVPlayer، لكن بعض الخوادم ترد به HLS). الروابط الأخرى
    /// بامتداد .ts/.m3u8 أو معرّف رقمي تحصل على البدائل نفسها، وغيرها
    /// يبقى كما هو. الاستعلام يُحفظ كما هو.
    /// الرابط الأصلي الدقيق أولاً، ثم بدائل الصيغة المعتادة بعده
    /// دون تكرار. لروابط الصوت المستوردة بلا امتداد مع توكن، حيث
    /// إضافة .m3u8 أولاً قد تفسد مساراً يعمل كما هو.
    static func exactFirstCandidates(for url: URL) -> [URL] {
        var result = [url]
        for candidate in streamCandidates(for: url) where !result.contains(candidate) {
            result.append(candidate)
        }
        return result
    }

    static func streamCandidates(for url: URL) -> [URL] {
        if url.isFileURL { return [url] }
        let ext = url.pathExtension.lowercased()
        let last = url.deletingPathExtension().lastPathComponent
        let isNumericId = !last.isEmpty && last.allSatisfy { $0.isNumber }
        let isLivePath = url.path.contains("/live/")
        guard ext == "m3u8" || ext == "ts" || (ext.isEmpty && (isNumericId || isLivePath)) else {
            return [url]
        }
        func variant(_ newExtension: String?) -> URL? {
            guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
                return nil
            }
            // percentEncodedPath حتى لا تُفكّ ترميزات اسم المستخدم وكلمة
            // المرور في رابط Xtream أو تتضاعف عند بناء البديل.
            var path = components.percentEncodedPath
            if ext == "m3u8" || ext == "ts" {
                path = String(path.dropLast(ext.count + 1))
            }
            if let newExtension {
                path += "." + newExtension
            }
            components.percentEncodedPath = path
            return components.url
        }
        var result: [URL] = []
        for candidate in [variant("m3u8"), variant(nil), variant("ts")] {
            if let candidate, !result.contains(candidate) {
                result.append(candidate)
            }
        }
        return result.isEmpty ? [url] : result
    }

    private func context(for kind: StreamKind) -> LoadContext? {
        kind == .video ? videoContext : audioContext
    }

    private func setContext(_ context: LoadContext?, kind: StreamKind) {
        if kind == .video { videoContext = context } else { audioContext = context }
    }

    private func setAttemptText(_ text: String?, kind: StreamKind) {
        if kind == .video { videoAttemptText = text } else { audioAttemptText = text }
    }

    func attemptText(for kind: StreamKind) -> String? {
        kind == .video ? videoAttemptText : audioAttemptText
    }

    /// عنصر مشغّل بترويسات مناسبة لبعض خوادم IPTV التي ترفض غياب
    /// User-Agent. لا تُحفظ أي بيانات اعتماد خارج الرابط نفسه وقت التشغيل.
    private func makeItem(url: URL, mimeType: String? = nil) -> AVPlayerItem {
        var options: [String: Any] = [
            "AVURLAssetHTTPHeaderFieldsKey": ["User-Agent": "Moalliq/3.3.1"],
            AVURLAssetPreferPreciseDurationAndTimingKey: false
        ]
        // بث صوت بلا امتداد: تلميح نوع المحتوى المعلن عند الاستيراد
        // يساعد المشغّل على التعرف عليه بدل تخمينه من المسار.
        if let mimeType, mimeType.hasPrefix("audio/"),
           !mimeType.contains("mpegurl") {
            options["AVURLAssetOutOfBandMIMETypeKey"] = mimeType
        }
        let asset = AVURLAsset(url: url, options: options)
        // لا نفرض مدة تخزين أمامي: فرض 5 ثوانٍ على بث حي قد يؤخر
        // البدء ويزيد التقطيع؛ الافتراضي التلقائي أنسب للبث المباشر.
        let item = AVPlayerItem(asset: asset)
        // لا سقف لمعدل البت أو الدقة حتى لا يختار المشغّل متغيراً
        // صوتياً فقط من قائمة HLS رئيسية.
        item.preferredPeakBitRate = 0
        item.preferredMaximumResolution = .zero
        item.canUseNetworkResourcesForLiveStreamingWhilePaused = true
        return item
    }

    /// بدء محاولة الصيغة الحالية بعد إغلاق أي محاولة سابقة تماماً، حتى
    /// لا يتعدد الاتصال عند المزوّد أثناء تجربة البدائل.
    private func startAttempt(kind: StreamKind, forcePlay: Bool = false) {
        guard var context = context(for: kind),
              context.candidates.indices.contains(context.index) else { return }
        closeStream(kind: kind, keepState: true)
        context.generation += 1
        setContext(context, kind: kind)
        let generation = context.generation
        let url = context.candidates[context.index]
        if kind == .video { videoURL = context.candidates.first } else { audioURL = context.candidates.first }
        setState(.loading, kind: kind)
        if context.candidates.count > 1 {
            let format = url.pathExtension.isEmpty ? "بلا امتداد" : "." + url.pathExtension.lowercased()
            setAttemptText("محاولة \(context.index + 1) من \(context.candidates.count): صيغة \(format)…", kind: kind)
        } else {
            setAttemptText(nil, kind: kind)
        }
        if kind == .video { videoLoaded = true } else { audioLoaded = true }
        if engineKind(for: kind) == .vlc {
            // VLC يقرأ الرابط الأصلي الدقيق كما هو: لا بدائل امتداد.
            setAttemptText(context.vlcAttempt > 0
                ? "محاولة VLC \(context.vlcAttempt + 1) من 2…"
                : nil, kind: kind)
            guard (isPlaying || forcePlay), waitingKind != kind else {
                // طرف منتظر للمزامنة: لا نفتح اتصاله ولا مهلته بعد؛
                // عند انتهاء الانتظار يُحمَّل من الحافة الحية.
                // بلا نية تشغيل لا نفتح اتصالاً ولا مهلة فشل؛
                // التشغيل التالي يعيد التحميل من الحافة الحية.
                if kind == .video { videoLoaded = false } else { audioLoaded = false }
                setState(.idle, kind: kind)
                return
            }
            let stream = vlcPlayer(for: kind, create: true)
            stream?.load(url: context.originalURL, isVideo: kind == .video)
            applyVolumes()
            scheduleAttemptTimeout(kind: kind, generation: generation)
            if waitingKind != kind, kind == .video || !useInternalAudio {
                stream?.play()
            }
            return
        }
        let item = makeItem(url: url, mimeType: context.index == 0 ? context.mimeType : nil)
        player(for: kind).replaceCurrentItem(with: item)
        observe(item: item, kind: kind)
        applyVolumes()
        scheduleAttemptTimeout(kind: kind, item: item, generation: generation)
        if isPlaying, waitingKind != kind, kind == .video || !useInternalAudio {
            player(for: kind).play()
        }
    }

    /// مهلة محاولة واحدة: إن لم يجهز البث خلال 15 ثانية عُدّ فاشلاً
    /// وانتقل للبديل التالي بدل التعليق الصامت.
    private func scheduleAttemptTimeout(kind: StreamKind, generation: Int) {
        let task = Task { [weak self] in
            // بدء VLC على بث صوت خام قد يتجاوز 15 ثانية ثم يعمل؛
            // 30 ثانية مهلة أطول معقولة دون إخفاء فشل حقيقي.
            try? await Task.sleep(nanoseconds: 30_000_000_000)
            guard let self, !Task.isCancelled else { return }
            guard self.context(for: kind)?.generation == generation,
                  (kind == .video ? self.videoState : self.audioState) == .loading else { return }
            if self.waitingKind == kind {
                // موقوف قصداً للمزامنة قبل جاهزيته؛ جدّد المهلة بدل الفشل.
                self.scheduleAttemptTimeout(kind: kind, generation: generation)
                return
            }
            self.handleVLCFailure(kind: kind, timedOut: true)
        }
        if kind == .video {
            videoTimeoutTask?.cancel()
            videoTimeoutTask = task
        } else {
            audioTimeoutTask?.cancel()
            audioTimeoutTask = task
        }
    }

    private func scheduleAttemptTimeout(kind: StreamKind, item: AVPlayerItem, generation: Int) {
        let task = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 15_000_000_000)
            guard let self, !Task.isCancelled else { return }
            guard self.player(for: kind).currentItem === item,
                  self.context(for: kind)?.generation == generation,
                  item.status != .readyToPlay else { return }
            self.handleAttemptFailure(kind: kind, item: item, error: nil, timedOut: true)
        }
        if kind == .video {
            videoTimeoutTask?.cancel()
            videoTimeoutTask = task
        } else {
            audioTimeoutTask?.cancel()
            audioTimeoutTask = task
        }
    }

    private func cancelAttemptTimeout(kind: StreamKind) {
        if kind == .video {
            videoTimeoutTask?.cancel()
            videoTimeoutTask = nil
        } else {
            audioTimeoutTask?.cancel()
            audioTimeoutTask = nil
        }
    }

    /// فشل محاولة: أغلقها أولاً، ثم جرّب البديل التالي مرة واحدة، أو
    /// اعرض سبباً عربياً دقيقاً مع إمكانية إعادة المحاولة يدوياً.
    private func handleAttemptFailure(kind: StreamKind, item: AVPlayerItem,
                                      error: Error?, timedOut: Bool) {
        guard player(for: kind).currentItem === item,
              var context = context(for: kind) else { return }
        cancelAttemptTimeout(kind: kind)
        ProblemLog.shared.log(
            "تشغيل",
            "فشلت محاولة \(context.index + 1) من \(context.candidates.count) لطرف \(kind == .video ? "الصورة" : "الصوت")\(timedOut ? " بالمهلة" : ""): \(ProblemLog.errorCode(error))")
        if context.index + 1 < context.candidates.count {
            context.index += 1
            setContext(context, kind: kind)
            statusMessage = kind == .video
                ? "لم تعمل صيغة قناة الفيديو الأولى؛ أجرّب صيغة بديلة…"
                : "لم تعمل صيغة صوت التعليق الأولى؛ أجرّب صيغة بديلة…"
            startAttempt(kind: kind)
            return
        }
        ProblemLog.shared.log(
            "تشغيل",
            "فشل نهائي لطرف \(kind == .video ? "الصورة" : "الصوت") بعد \(context.candidates.count) محاولة: \(ProblemLog.errorCode(error))")
        closeStream(kind: kind, keepState: true)
        if kind == .audio {
            audioFailedKeepPicturePlaying()
        }
        setAttemptText(nil, kind: kind)
        setState(.failed(failureText(for: kind, error: error, timedOut: timedOut,
                                     attempts: context.candidates.count,
                                     isImportedAudio: context.isImportedAudio)), kind: kind)
    }

    private func handleVLCReady(kind: StreamKind) {
        guard engineKind(for: kind) == .vlc else { return }
        cancelAttemptTimeout(kind: kind)
        setAttemptText(nil, kind: kind)
        setState(.ready, kind: kind)
        ProblemLog.shared.log("تشغيل", "جاهز طرف \(kind == .video ? "الصورة" : "الصوت") بمحرك VLC")
        if kind == .video {
            videoHasPicture = true
            videoIsAudioOnly = false
            internalAudioTracks = []
            selectedInternalAudioTrackId = nil
        }
        applyVolumes()
        if isPlaying, waitingKind != kind {
            playSide(kind)
        }
        audioBecameReady()
    }

    private func handleVLCFailure(kind: StreamKind, timedOut: Bool = false) {
        guard engineKind(for: kind) == .vlc,
              var context = context(for: kind) else { return }
        cancelAttemptTimeout(kind: kind)
        ProblemLog.shared.log(
            "تشغيل",
            "فشل طرف \(kind == .video ? "الصورة" : "الصوت") بمحرك VLC\(timedOut ? " بالمهلة" : "")، محاولة \(context.vlcAttempt + 1) من 2")
        // مهلة أولى: إعادة تلقائية واحدة بعد إغلاق هذا الطرف فقط،
        // فلا اتصالان ولا مساس بالطرف الآخر أو الصورة الشغالة.
        if timedOut, context.vlcAttempt == 0, isPlaying {
            context.vlcAttempt = 1
            context.index = 0
            setContext(context, kind: kind)
            statusMessage = kind == .audio
                ? "تأخر بدء صوت VLC؛ أعيد المحاولة مرة واحدة والصورة مستمرة…"
                : "تأخر بدء صورة VLC؛ أعيد المحاولة مرة واحدة…"
            ProblemLog.shared.log("تشغيل", "إعادة محاولة VLC تلقائية 2 من 2 لطرف \(kind == .video ? "الصورة" : "الصوت")")
            startAttempt(kind: kind, forcePlay: true)
            if kind == .audio, isPlaying, hasVideo,
               videoState == .ready, waitingKind != .video {
                // الصورة تستمر، ومزامنة التبديل المعلقة تبقى حتى
                // جاهزية محاولة الصوت الثانية.
                playSide(.video)
            }
            return
        }
        closeStream(kind: kind, keepState: true)
        if kind == .audio {
            audioFailedKeepPicturePlaying()
        }
        setAttemptText(nil, kind: kind)
        let subject = kind == .video ? "قناة الفيديو" : "صوت التعليق"
        let tokenHint = context.isImportedAudio
            ? " تأكد أن توكن ملف الصوتيات سارٍ، أو جرّب صوتاً آخر."
            : ""
        setState(.failed(timedOut
            ? "تعذّر تشغيل \(subject) بمحرك VLC: لم يرد البث خلال المهلة. اضغط «إعادة المحاولة» أو جرّب قناة أخرى.\(tokenHint)"
            : "تعذّر تشغيل \(subject) بمحرك VLC. قد يكون الرابط منتهياً أو الخادم رافضاً أو حد الاتصالات مستهلكاً. اضغط «إعادة المحاولة» أو جرّب محرك آبل من الإعدادات.\(tokenHint)"),
            kind: kind)
    }

    /// إعادة محاولة يدوية من أول صيغة، بعد إغلاق أي بث حالي.
    func retryStream(kind: StreamKind) {
        ProblemLog.shared.log("تشغيل",
                              "إعادة محاولة يدوية لطرف \(kind == .video ? "الصورة" : "الصوت")")
        guard var context = context(for: kind), !context.candidates.isEmpty else {
            statusMessage = "لا قناة محمّلة لإعادة محاولتها بعد."
            return
        }
        context.index = 0
        setContext(context, kind: kind)
        statusMessage = nil
        if kind == .audio { useInternalAudio = false }
        startAttempt(kind: kind, forcePlay: true)
        if !isPlaying {
            // إعادة المحاولة تعني نية تشغيل هذا الطرف على الأقل.
            playSide(kind)
        }
    }

    func canRetry(kind: StreamKind) -> Bool {
        context(for: kind)?.candidates.isEmpty == false
    }

    private func player(for kind: StreamKind) -> AVPlayer {
        kind == .video ? videoPlayer : audioPlayer
    }

    /// إغلاق بث فوراً وإلغاء تحميله حتى لا يبقى اتصال معلّق عند المزوّد.
    /// الرابط والاختيار يبقيان لإعادة التشغيل لاحقاً.
    func closeStream(kind: StreamKind, keepState: Bool = false) {
        cancelAttemptTimeout(kind: kind)
        if kind == .video { videoLoaded = false } else { audioLoaded = false }
        vlcPlayer(for: kind)?.stop()
        let player = player(for: kind)
        player.pause()
        player.replaceCurrentItem(with: nil)
        switch kind {
        case .video:
            videoStatusObservation?.invalidate()
            videoStatusObservation = nil
            if let videoFailureToken {
                NotificationCenter.default.removeObserver(videoFailureToken)
                self.videoFailureToken = nil
            }
            inspectedVideoItem = nil
            pictureCheckedItem = nil
            presentationSizeObservation?.invalidate()
            presentationSizeObservation = nil
            if !keepState {
                videoHasPicture = false
                videoIsAudioOnly = false
            }
            if videoURL != nil, !keepState { videoState = .idle }
        case .audio:
            audioStatusObservation?.invalidate()
            audioStatusObservation = nil
            if let audioFailureToken {
                NotificationCenter.default.removeObserver(audioFailureToken)
                self.audioFailureToken = nil
            }
            if audioURL != nil, !keepState { audioState = .idle }
        }
    }

    /// إعادة إنشاء عناصر المشغّلين بعد إغلاقهما عند الإيقاف.
    private func ensureLoadedItems() {
        // إعادة التحميل بعد إيقاف تبدأ من أول صيغة مرشحة من جديد.
        if !videoLoaded, var context = videoContext {
            context.index = 0
            videoContext = context
            startAttempt(kind: .video)
        }
        if !useInternalAudio, !audioLoaded, var context = audioContext {
            context.index = 0
            audioContext = context
            startAttempt(kind: .audio)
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
        guard videoEngineKind == .apple else {
            connectionMessage = "مسارات الصوت الداخلية متاحة مع مشغّل آبل للصورة فقط؛ محرك الصورة الحالي VLC. اختر صوتاً خارجياً أو بدّل محرك الصورة لآبل من الإعدادات."
            return
        }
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
            playSide(.video)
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

    /// كشف صورة بث الفيديو من حجم العرض ومسارات الفيديو. إن كان البث
    /// صوتياً فقط فعلاً (لا مسار فيديو ولا حجم عرض بعد مهلة قصيرة)
    /// نجرّب صيغة الرابط البديلة التالية، أو نعرض رسالة صريحة بدل
    /// منطقة سوداء صامتة. اختيار مسار صوت داخلي لا يلغي الفيديو:
    /// الاختيار في مجموعة audible فقط.
    private func inspectVideoPicture(for item: AVPlayerItem) {
        presentationSizeObservation?.invalidate()
        presentationSizeObservation = item.observe(
            \.presentationSize, options: [.initial, .new]
        ) { [weak self] observedItem, _ in
            let size = observedItem.presentationSize
            Task { @MainActor [weak self] in
                guard let self, self.videoPlayer.currentItem === observedItem else { return }
                if size.width > 0, size.height > 0 {
                    self.videoHasPicture = true
                    self.videoIsAudioOnly = false
                }
            }
        }
        Task { [weak self] in
            // مهلة قصيرة: بعض بثوث HLS تعلن مساراتها بعد الجاهزية بلحظات.
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard let self, self.videoPlayer.currentItem === item,
                  item.status == .readyToPlay else { return }
            if item.presentationSize.width > 0, item.presentationSize.height > 0 {
                self.videoHasPicture = true
                self.videoIsAudioOnly = false
                return
            }
            let videoTracks = (try? await item.asset.loadTracks(withMediaType: .video)) ?? []
            guard self.videoPlayer.currentItem === item else { return }
            if !videoTracks.isEmpty {
                // مسار فيديو موجود وحجم العرض لم يُعلن بعد؛ الصورة قادمة.
                self.videoHasPicture = true
                self.videoIsAudioOnly = false
                return
            }
            self.videoHasPicture = false
            self.videoIsAudioOnly = true
            if let context = self.videoContext,
               context.index + 1 < context.candidates.count {
                self.statusMessage = "صيغة قناة الفيديو الحالية صوتية فقط بلا صورة؛ أجرّب صيغة بديلة…"
                self.handleAttemptFailure(kind: .video, item: item,
                                          error: nil, timedOut: false)
            } else {
                self.statusMessage = "هذه القناة تبث صوتاً فقط بلا مسار صورة في صيغها المتاحة لمشغّل iOS. جرّب قناة أخرى أو مصدر الصورة الافتراضي."
            }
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
                    ProblemLog.shared.log("تشغيل",
                                          "جاهز طرف \(kind == .video ? "الصورة" : "الصوت")")
                    self.cancelAttemptTimeout(kind: kind)
                    self.setAttemptText(nil, kind: kind)
                    self.setState(.ready, kind: kind)
                    // فحص المسارات الداخلية مرة واحدة عند الجاهزية فقط،
                    // لا مع كل محاولة صيغة قد تفشل.
                    if kind == .video, self.inspectedVideoItem !== observedItem {
                        self.inspectedVideoItem = observedItem
                        self.inspectInternalAudioTracks(for: observedItem)
                    }
                    if kind == .video, self.pictureCheckedItem !== observedItem {
                        self.pictureCheckedItem = observedItem
                        self.inspectVideoPicture(for: observedItem)
                    }
                    if self.isPlaying, self.waitingKind != kind {
                        self.player(for: kind).play()
                    }
                    self.audioBecameReady()
                case .failed:
                    self.handleAttemptFailure(kind: kind, item: observedItem,
                                              error: observedItem.error, timedOut: false)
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
                self.handleAttemptFailure(kind: kind, item: item,
                                          error: item.error, timedOut: false)
            }
        }
        // مراقب فشل واحد لكل طرف: السابق يُزال حتى لا تتراكم المراقبون
        // مع كل تبديل قناة أو محاولة صيغة.
        switch kind {
        case .video:
            if let videoFailureToken {
                NotificationCenter.default.removeObserver(videoFailureToken)
            }
            videoFailureToken = token
        case .audio:
            if let audioFailureToken {
                NotificationCenter.default.removeObserver(audioFailureToken)
            }
            audioFailureToken = token
        }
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

    /// سبب فشل عربي دقيق قدر ما يسمح به خطأ AVPlayer، دون ادعاء يقين.
    /// حدّ صادق: AVPlayer يدعم HLS أساساً؛ قناة بصيغة MPEG-TS خام أو
    /// ترميز غير مدعوم قد تعمل في مشغّلات أخرى ولا تعمل هنا مهما جرّبنا.
    private func failureText(for kind: StreamKind, error: Error?,
                             timedOut: Bool, attempts: Int,
                             isImportedAudio: Bool = false) -> String {
        let subject = kind == .video ? "قناة الفيديو" : "صوت التعليق"
        let tried = attempts > 1 ? " جرّبت \(attempts) صيغ للرابط." : ""
        let tokenHint = isImportedAudio
            ? " وإن كان هذا الصوت من ملف صوتيات برابط توكن، فقد يكون التوكن مرفوضاً أو منتهياً؛ تأكد من خانة التوكن في الإعدادات ثم اضغط «إعادة المحاولة»."
            : ""
        if timedOut {
            return "تعذّر تشغيل \(subject): لم يرد البث خلال المهلة.\(tried) السبب المحتمل: خادم بطيء أو رابط لا يصل أو حد اتصالات مستهلك. اضغط «إعادة المحاولة» أو جرّب قناة أخرى.\(tokenHint)"
        }
        let nsError = error as NSError?
        let underlying = nsError?.userInfo[NSUnderlyingErrorKey] as? NSError
        let codes = [nsError?.code, underlying?.code].compactMap { $0 }
        if codes.contains(where: { [-1009, -1005].contains($0) }) {
            return "تعذّر تشغيل \(subject): لا اتصال بالشبكة أو انقطع.\(tried) تأكد من اتصالك ثم أعد المحاولة."
        }
        if codes.contains(where: { [-1003, -1004, -1001].contains($0) }) {
            return "تعذّر تشغيل \(subject): تعذّر الوصول إلى خادم القناة.\(tried) قد يكون الخادم متوقفاً أو الرابط قديماً أو الاتصال محجوباً."
        }
        if codes.contains(where: { [-1011, -1100, -11828].contains($0) }) {
            return "تعذّر تشغيل \(subject): الخادم رفض الرابط أو لم يجده.\(tried) قد تكون بيانات الاشتراك أو حد الاتصالات أو انتهاء الرابط هو السبب.\(tokenHint)"
        }
        return "تعذّر تشغيل \(subject).\(tried) السبب المحتمل: صيغة بث لا يدعمها مشغّل iOS (يدعم HLS/m3u8 أساساً، وبعض القنوات MPEG-TS خام تعمل في مشغّلات أخرى ولا تعمل هنا)، أو رابط يحتاج تسجيل دخول. جرّب «إعادة المحاولة»، أو بدّل محرك هذا الطرف إلى VLC من الإعدادات، أو جرّب قناة بديلة.\(tokenHint)"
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
        // طرف VLC يعود للحافة الحية بإعادة تحميل رابطه الأصلي،
        // إذ لا قفز موثوقاً في بثه الحي. طرف آبل يقفز داخل عنصره.
        if videoEngineKind == .vlc, hasVideo {
            if var context = videoContext {
                context.index = 0
                videoContext = context
            }
            startAttempt(kind: .video)
        }
        if audioEngineKind == .vlc, hasAudio {
            if var context = audioContext {
                context.index = 0
                audioContext = context
            }
            startAttempt(kind: .audio)
        }
        ensureLoadedItems()

        // إيقاف مؤقت أثناء القفز للحافة الحية حتى يبدأ الطرفان معاً.
        // طرف VLC لا يُوقف قبل جاهزيته وإلا لم يصل لحالة التشغيل أصلاً؛
        // هو محمّل تواً من الحافة الحية فيُترك يعمل.
        if videoEngineKind == .apple { pauseSide(.video) }
        if audioEngineKind == .apple { pauseSide(.audio) }
        // انتظار جاهزية الطرفين أولاً حتى لا تُحسب الإزاحة أثناء التخزين المؤقت.
        if hasVideo { await waitForReady(kind: .video) }
        if hasAudio { await waitForReady(kind: .audio) }
        guard isPlaying else { return }
        if hasVideo, videoEngineKind == .apple { await seekToLiveEdge(videoPlayer) }
        if hasAudio, audioEngineKind == .apple { await seekToLiveEdge(audioPlayer) }
        guard isPlaying else { return }

        if hasVideo { playSide(.video) }
        if hasAudio { playSide(.audio) }

        let effectiveOffset = targetOffset
            + Double(audioDelayMs - videoDelayMs) / 1000.0
        if effectiveOffset != 0, hasVideo, hasAudio {
            beginWait(delta: effectiveOffset)
        }
    }

    /// انتظار جاهزية بث للتشغيل بمهلة قصوى، حتى تبدأ المزامنة من نقطة معلومة.
    private func waitForReady(kind: StreamKind) async {
        for _ in 0..<100 {
            if !isPlaying { return }
            let state = kind == .video ? videoState : audioState
            if state == .ready { return }
            if case .failed = state { return }
            if state == .idle { return }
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
        // القفز لنهاية النطاق تماماً قد يعلّق الفيديو عند الحافة بلا
        // إطار (صوت يعمل وصورة سوداء)؛ نستهدف قبل الحافة بثانية.
        let backoff = min(1.0, max(range.duration.seconds / 2, 0))
        let target = CMTimeSubtract(end, CMTime(seconds: backoff, preferredTimescale: 600))
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            player.seek(to: target,
                        toleranceBefore: CMTime(seconds: 1, preferredTimescale: 600),
                        toleranceAfter: CMTime(seconds: 1, preferredTimescale: 600)) { _ in
                continuation.resume()
            }
        }
    }

    // MARK: - ضبط الإزاحة

    /// تعيين الإزاحة المطلوبة (-120...+120 ثانية) وتطبيق الفرق فوراً أثناء التشغيل.
    func setOffset(_ seconds: Double, source: OffsetSource = .manual) {
        offsetSource = source
        let clamped = min(max(seconds.rounded(), -120), 120)
        ProblemLog.shared.log("مزامنة",
                              "تعيين إزاحة \(safeRoundedInt(clamped, limit: 120)) ثانية (\(source == .automatic ? "تلقائية" : "يدوية"))")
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
        pauseSide(kind)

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
                // النشر عند تغيّر الثانية المعروضة فقط: النشر كل
                // 100ms كان يعيد رسم كل التبويبات أثناء التشغيل.
                let displayed = remaining.rounded(.up)
                if self.waitRemaining?.rounded(.up) != displayed {
                    self.waitRemaining = displayed
                }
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
            if engineKind(for: kind) == .vlc,
               !(kind == .video ? videoLoaded : audioLoaded) {
                startAttempt(kind: kind, forcePlay: true)
            } else {
                playSide(kind)
            }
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
            if engineKind(for: kind) == .vlc,
               !(kind == .video ? videoLoaded : audioLoaded) {
                startAttempt(kind: kind, forcePlay: true)
            } else {
                playSide(kind)
            }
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
        for item in favoriteChannels {
            recordCloudTombstone("favorite:\(item.id)")
        }
        for item in recentChannels {
            recordCloudTombstone("recent:\(item.id)")
        }
        setFavoriteChannels([])
        setRecentChannels([])
        defaults.removeObject(forKey: Keys.favorites)
        defaults.removeObject(forKey: Keys.recentChannels)
        cloudSyncLocalChanged()
    }

    /// حذف كل القنوات المدمجة المحفوظة (من إعدادات البيانات).
    func deleteAllSetups() {
        for setup in setups {
            recordCloudTombstone("setup:\(setup.id.uuidString)")
        }
        setups = []
        defaults.removeObject(forKey: Keys.setups)
        cloudSyncLocalChanged()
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
        recordCloudTombstone("setup:\(setup.id.uuidString)")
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
        cloudSyncLocalChanged()
    }
}
