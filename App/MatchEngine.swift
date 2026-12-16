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
        didSet { videoPlayer.volume = Float(min(max(originalVolume, 0), 1)) }
    }
    @Published var commentaryVolume: Double = 1 {
        didSet { audioPlayer.volume = Float(min(max(commentaryVolume, 0), 1)) }
    }

    /// الإزاحة المطلوبة بالثواني: موجبة = الصوت متأخر عن الصورة،
    /// سالبة = الصوت متقدم على الصورة.
    @Published private(set) var targetOffset: Double = 0

    /// عدّاد الانتظار أثناء تطبيق الإزاحة، ووصف الطرف المنتظر.
    @Published private(set) var waitRemaining: Double?
    @Published private(set) var waitDescription: String?

    @Published var statusMessage: String?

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
    }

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
    }

    deinit {
        videoStatusObservation?.invalidate()
        audioStatusObservation?.invalidate()
        for token in notificationTokens {
            NotificationCenter.default.removeObserver(token)
        }
    }

    var hasVideo: Bool { videoURL != nil }
    var hasAudio: Bool { audioURL != nil }
    var hasAnyStream: Bool { hasVideo || hasAudio }

    // MARK: - تحميل البث

    /// يحمّل رابط بث مباشر في المشغّل المناسب. يعيد true إن كان الرابط صالحاً.
    @discardableResult
    func load(kind: StreamKind, urlString: String, name: String? = nil) -> Bool {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            statusMessage = "الرابط غير صالح. الصق رابط بث مباشر يبدأ بـ http أو https."
            return false
        }
        statusMessage = nil

        let item = AVPlayerItem(url: url)
        switch kind {
        case .video:
            videoURL = url
            videoName = name ?? linkTitle(trimmed)
            videoState = .loading
            videoPlayer.replaceCurrentItem(with: item)
            videoPlayer.volume = Float(min(max(originalVolume, 0), 1))
            observe(item: item, kind: .video)
            remember(link: trimmed, kind: .video)
        case .audio:
            audioURL = url
            audioName = name ?? linkTitle(trimmed)
            audioState = .loading
            audioPlayer.replaceCurrentItem(with: item)
            audioPlayer.volume = Float(min(max(commentaryVolume, 0), 1))
            observe(item: item, kind: .audio)
            remember(link: trimmed, kind: .audio)
        }

        if isPlaying, waitingKind != kind {
            // بث جديد أثناء التشغيل: يبدأ من الحافة الحية، والإزاحة الحالية
            // تبقى تقريبية حتى يضغط المستخدم «مزامنة من البث المباشر».
            player(for: kind).play()
        }
        return true
    }

    private func player(for kind: StreamKind) -> AVPlayer {
        kind == .video ? videoPlayer : audioPlayer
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
        statusMessage = nil
        isPlaying = true
        Task { await syncToLiveEdgeAndApplyOffset() }
    }

    func pause() {
        isPlaying = false
        cancelWait()
        videoPlayer.pause()
        audioPlayer.pause()
        // الإيقاف يفسد الإزاحة في بث حي؛ التشغيل التالي يزامن من الحافة الحية.
        appliedOffset = 0
    }

    /// إعادة الطرفين إلى الحافة الحية وتطبيق الإزاحة من جديد.
    func syncFromLive() {
        guard hasAnyStream else {
            statusMessage = "حمّل رابط قناة الفيديو ورابط صوت التعليق أولاً."
            return
        }
        statusMessage = nil
        isPlaying = true
        Task { await syncToLiveEdgeAndApplyOffset() }
    }

    private func syncToLiveEdgeAndApplyOffset() async {
        cancelWait()
        appliedOffset = 0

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

        if targetOffset != 0, hasVideo, hasAudio {
            beginWait(delta: targetOffset)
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
    func setOffset(_ seconds: Double) {
        let clamped = min(max(seconds.rounded(), -120), 120)
        // إن كان هناك انتظار جارٍ، احسب ما تحقق منه حتى الآن قبل إلغائه.
        settlePartialWait()
        cancelWait()
        targetOffset = clamped

        guard isPlaying, hasVideo, hasAudio else {
            // أثناء الإيقاف تُحفظ الإزاحة وتُطبَّق عند التشغيل من الحافة الحية.
            return
        }
        let delta = clamped - appliedOffset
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

    // MARK: - إعدادات المباريات المحفوظة

    @discardableResult
    func saveSetup(name: String, videoURL: String, audioURL: String) -> Bool {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let video = videoURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let audio = audioURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, !video.isEmpty, !audio.isEmpty else {
            statusMessage = "للحفظ: اكتب اسماً للإعداد وتأكد أن رابطي الفيديو والصوت موجودان."
            return false
        }
        let setup = MatchSetup(
            name: trimmedName,
            videoURL: video,
            audioURL: audio,
            offsetSeconds: targetOffset
        )
        setups.removeAll { $0.name == trimmedName }
        setups.insert(setup, at: 0)
        persistSetups()
        statusMessage = "تم حفظ إعداد «\(trimmedName)» مع إزاحة \(Int(targetOffset)) ثانية."
        return true
    }

    func deleteSetup(_ setup: MatchSetup) {
        setups.removeAll { $0.id == setup.id }
        persistSetups()
    }

    /// استعادة إعداد محفوظ: تحميل الرابطين وتعيين الإزاحة والتشغيل من الحافة الحية.
    func applySetup(_ setup: MatchSetup) {
        cancelWait()
        targetOffset = min(max(setup.offsetSeconds.rounded(), -120), 120)
        appliedOffset = 0
        let videoOK = load(kind: .video, urlString: setup.videoURL)
        let audioOK = load(kind: .audio, urlString: setup.audioURL)
        if videoOK, audioOK {
            isPlaying = true
            Task { await syncToLiveEdgeAndApplyOffset() }
        }
    }

    private func persistSetups() {
        if let data = try? JSONEncoder().encode(setups) {
            defaults.set(data, forKey: Keys.setups)
        }
    }
}
