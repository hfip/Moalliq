import Foundation

/// نوع البث الذي يتعامل معه التطبيق: قناة فيديو أو صوت تعليق.
enum StreamKind: String, CaseIterable, Identifiable {
    case video
    case audio

    var id: String { rawValue }

    var title: String {
        switch self {
        case .video: return "قنوات فيديو"
        case .audio: return "قنوات صوت"
        }
    }
}

/// قناة واحدة من قائمة M3U يدخلها المستخدم.
struct Channel: Identifiable, Equatable {
    let name: String
    let group: String?
    let url: String

    var id: String { url + "|" + name }
}

/// مرجع قناة مختارة: من مصدر محفوظ (اشتراك أو قائمة) أو رابط مباشر.
/// لقنوات الاشتراك يُحفظ معرّف القناة واسمها فقط، لا الرابط الكامل
/// حتى لا تُحفظ كلمة المرور داخل الإعدادات.
struct ChannelRef: Codable, Equatable {
    var sourceId: UUID?
    var channelKey: String?
    var channelName: String?
    var directURL: String?

    private enum CodingKeys: String, CodingKey {
        case sourceId, channelKey, channelName, directURL
    }

    init(sourceId: UUID? = nil, channelKey: String? = nil,
         channelName: String? = nil, directURL: String? = nil) {
        self.sourceId = sourceId
        self.channelKey = channelKey
        self.channelName = channelName
        self.directURL = directURL
    }

    /// توافق رجعي دفاعي: حقل ناقص أو تالف من إصدار قديم لا يمنع
    /// فتح التطبيق؛ يصبح فارغاً ويبقى بقية المرجع صالحاً.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sourceId = try? container.decodeIfPresent(UUID.self, forKey: .sourceId)
        channelKey = try? container.decodeIfPresent(String.self, forKey: .channelKey)
        channelName = try? container.decodeIfPresent(String.self, forKey: .channelName)
        directURL = try? container.decodeIfPresent(String.self, forKey: .directURL)
    }
}

/// «قناة مدمجة» محفوظة: مصدر فيديو ومصدر صوت وتأخير بدء كل منهما
/// بالملي ثانية وإزاحة المزامنة بالثواني. الاسم اختياري عند الإنشاء.
struct MatchSetup: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var videoURL: String
    var audioURL: String
    var offsetSeconds: Double
    var videoRef: ChannelRef?
    var audioRef: ChannelRef?
    var videoDelayMs: Int?
    var audioDelayMs: Int?
    /// الصوت من مسار داخلي في قناة الفيديو نفسها (اتصال واحد).
    var useInternalAudio: Bool?
    var internalAudioLanguage: String?

    private enum CodingKeys: String, CodingKey {
        case id, name, videoURL, audioURL, offsetSeconds
        case videoRef, audioRef, videoDelayMs, audioDelayMs
        case useInternalAudio, internalAudioLanguage
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? container.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        name = (try? container.decodeIfPresent(String.self, forKey: .name)) ?? "قناة مدمجة"
        videoURL = (try? container.decodeIfPresent(String.self, forKey: .videoURL)) ?? ""
        audioURL = (try? container.decodeIfPresent(String.self, forKey: .audioURL)) ?? ""
        let rawOffset = (try? container.decodeIfPresent(Double.self, forKey: .offsetSeconds)) ?? 0
        offsetSeconds = rawOffset.isFinite ? min(max(rawOffset, -120), 120) : 0
        videoRef = try? container.decodeIfPresent(ChannelRef.self, forKey: .videoRef)
        audioRef = try? container.decodeIfPresent(ChannelRef.self, forKey: .audioRef)
        let rawVideoDelay = (try? container.decodeIfPresent(Int.self, forKey: .videoDelayMs)) ?? 0
        let rawAudioDelay = (try? container.decodeIfPresent(Int.self, forKey: .audioDelayMs)) ?? 0
        videoDelayMs = min(max(rawVideoDelay, -120_000), 120_000)
        audioDelayMs = min(max(rawAudioDelay, -120_000), 120_000)
        useInternalAudio = (try? container.decodeIfPresent(Bool.self, forKey: .useInternalAudio)) ?? false
        internalAudioLanguage = try? container.decodeIfPresent(String.self, forKey: .internalAudioLanguage)
    }

    var effectiveVideoDelayMs: Int { videoDelayMs ?? 0 }
    var effectiveAudioDelayMs: Int { audioDelayMs ?? 0 }

    init(id: UUID = UUID(), name: String, videoURL: String, audioURL: String,
         offsetSeconds: Double, videoRef: ChannelRef? = nil, audioRef: ChannelRef? = nil,
         videoDelayMs: Int = 0, audioDelayMs: Int = 0,
         useInternalAudio: Bool = false, internalAudioLanguage: String? = nil) {
        self.id = id
        self.name = name
        self.videoURL = videoURL
        self.audioURL = audioURL
        self.offsetSeconds = offsetSeconds
        self.videoRef = videoRef
        self.audioRef = audioRef
        self.videoDelayMs = videoDelayMs
        self.audioDelayMs = audioDelayMs
        self.useInternalAudio = useInternalAudio
        self.internalAudioLanguage = internalAudioLanguage
    }
}

/// نوع مصدر القنوات المحفوظ.
enum SourceKind: String, Codable, CaseIterable, Identifiable {
    case xtream
    case m3u

    init(from decoder: Decoder) throws {
        let raw = try? decoder.singleValueContainer().decode(String.self)
        self = SourceKind(rawValue: raw ?? "") ?? .m3u
    }

    var id: String { rawValue }
    var title: String {
        switch self {
        case .xtream: return "اشتراك IPTV (Xtream)"
        case .m3u: return "قائمة M3U"
        }
    }
}

/// مصدر قنوات محفوظ باسم: اشتراك Xtream أو قائمة M3U.
/// كلمة مرور الاشتراك لا تُحفظ هنا أبداً؛ مكانها Keychain فقط.
struct IPTVSource: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var kind: SourceKind
    var host: String?
    var username: String?
    var playlistURL: String?
    /// حد الاتصالات المتزامنة كما أبلغه خادم Xtream (max_connections).
    var maxConnections: Int?

    private enum CodingKeys: String, CodingKey {
        case id, name, kind, host, username, playlistURL, maxConnections
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? container.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        name = (try? container.decodeIfPresent(String.self, forKey: .name)) ?? "مصدر محفوظ"
        kind = (try? container.decodeIfPresent(SourceKind.self, forKey: .kind)) ?? .m3u
        host = try? container.decodeIfPresent(String.self, forKey: .host)
        username = try? container.decodeIfPresent(String.self, forKey: .username)
        playlistURL = try? container.decodeIfPresent(String.self, forKey: .playlistURL)
        let rawMax = try? container.decodeIfPresent(Int.self, forKey: .maxConnections)
        maxConnections = rawMax.flatMap { $0 > 0 ? min($0, 100) : nil }
    }

    init(id: UUID = UUID(), name: String, kind: SourceKind,
         host: String? = nil, username: String? = nil, playlistURL: String? = nil,
         maxConnections: Int? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.host = host
        self.username = username
        self.playlistURL = playlistURL
        self.maxConnections = maxConnections
    }
}

/// قناة من مصدر محفوظ. رابط قناة الاشتراك يُبنى عند التشغيل فقط
/// ولا يُخزَّن، لأنه يحتوي كلمة المرور.
struct SourceChannel: Identifiable, Equatable {
    let sourceId: UUID
    let key: String
    let name: String
    let group: String?
    let streamId: Int?
    let directURL: String?
    /// رقم القناة في الاشتراك كما يبلّغه الخادم (حقل num) إن توفر.
    var channelNumber: Int? = nil
    /// معرّف القناة في دليل البرامج EPG (حقل epg_channel_id) إن توفر.
    var epgChannelId: String? = nil

    var id: String { sourceId.uuidString + "|" + key }

    /// رقم القناة كما يظهر للمستخدم: num إن وُجد، وإلا stream_id موسوماً بوضوح.
    var numberLabel: String? {
        if let channelNumber { return "رقم \(channelNumber)" }
        if let streamId { return "معرّف \(streamId)" }
        return nil
    }
}

/// لقطة قناة مفضلة أو حديثة، محفوظة محلياً بلا أي رابط أو كلمة مرور.
struct SavedChannel: Identifiable, Codable, Equatable {
    var sourceId: UUID
    var channelKey: String
    var name: String
    var group: String?

    var id: String { sourceId.uuidString + "|" + channelKey }

    private enum CodingKeys: String, CodingKey {
        case sourceId, channelKey, name, group
    }

    init(sourceId: UUID, channelKey: String, name: String, group: String? = nil) {
        self.sourceId = sourceId
        self.channelKey = channelKey
        self.name = name
        self.group = group
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sourceId = (try? container.decodeIfPresent(UUID.self, forKey: .sourceId)) ?? UUID()
        channelKey = (try? container.decodeIfPresent(String.self, forKey: .channelKey)) ?? ""
        name = (try? container.decodeIfPresent(String.self, forKey: .name)) ?? "قناة محفوظة"
        group = try? container.decodeIfPresent(String.self, forKey: .group)
    }
}

/// تصنيف قنوات من اشتراك Xtream.
struct XtreamCategory: Identifiable, Equatable {
    let id: String
    let name: String
}

/// مصدر إزاحة المزامنة الحالية كما يظهر للمستخدم.
enum OffsetSource: String {
    case manual
    case automatic

    var title: String {
        switch self {
        case .manual: return "يدوية"
        case .automatic: return "تلقائية"
        }
    }
}

/// وصف عربي واضح لإزاحة المزامنة.
/// القيمة الموجبة تعني أن صوت التعليق متأخر عن الصورة، والسالبة تعني أنه متقدم عليها.
/// تحويل آمن لأي قيمة محفوظة/محسوبة: NaN أو اللانهاية أو قيمة ضخمة
/// لا تكرش التطبيق عند العرض أو التسجيل.
func safeRoundedInt(_ value: Double, limit: Double = 1_000_000) -> Int {
    guard value.isFinite else { return 0 }
    return Int(min(max(value.rounded(), -limit), limit))
}

func offsetDescription(_ seconds: Double) -> String {
    let value = safeRoundedInt(seconds, limit: 120)
    if value == 0 { return "الصوت والصورة متطابقان" }
    if value > 0 { return "صوت التعليق متأخر عن الصورة \(value) ثانية" }
    return "صوت التعليق متقدم على الصورة \(-value) ثانية"
}

/// عنوان قصير مقروء لرابط بث، لعرضه في قوائم آخر الروابط.
func linkTitle(_ link: String) -> String {
    guard let url = URL(string: link) else { return link }
    let name = url.lastPathComponent.removingPercentEncoding ?? url.lastPathComponent
    if !name.isEmpty, name != "/" {
        return name
    }
    return url.host ?? link
}

/// مسار صوت داخلي متاح في قناة الفيديو نفسها (HLS audio rendition).
struct InternalAudioTrack: Identifiable, Equatable {
    let id: Int
    let name: String
    let languageCode: String?

    var isArabic: Bool {
        if let languageCode, languageCode.lowercased().hasPrefix("ar") { return true }
        return name.contains("عرب") || name.localizedCaseInsensitiveContains("arabic")
    }

    var displayName: String {
        if let languageCode, !languageCode.isEmpty,
           !name.localizedCaseInsensitiveContains(languageCode) {
            return "\(name) (\(languageCode))"
        }
        return name
    }
}

/// تحذير قبل بدء بث ثانٍ من مصدر حدّه اتصال واحد.
struct ConnectionWarning: Identifiable, Equatable {
    let id = UUID()
    let sourceName: String
    let message: String
}


/// برنامج واحد من دليل EPG (XMLTV) لقناة في الاشتراك.
struct EPGProgramme: Equatable {
    let epgChannelId: String
    let title: String
    let description: String?
    let start: Date
    let stop: Date
}

/// قناة تنقل مباراة معينة، مع تخمين لغة تعليقها من اسمها وتصنيفها.
struct MatchChannelEntry: Identifiable, Equatable {
    let channel: SourceChannel
    let programmeTitle: String
    let languageGuess: String
    /// أُضيفت يدوياً لتصحيح تجميع الدليل.
    var addedManually: Bool = false

    var id: String { channel.id }
}

/// مباراة/حدث مجمّع من دليل اليوم: عنوان ووقت والقنوات الناقلة.
struct MatchEvent: Identifiable, Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    var entries: [MatchChannelEntry]
    let isSportsLikely: Bool

    func isLive(now: Date = Date()) -> Bool { now >= start && now < end }
    func hasEnded(now: Date = Date()) -> Bool { now >= end }

    var languagesSummary: String {
        var seen: [String] = []
        for entry in entries where !seen.contains(entry.languageGuess) {
            seen.append(entry.languageGuess)
        }
        return seen.joined(separator: "، ")
    }
}

/// تخمين لغة تعليق قناة من اسمها وتصنيفها. تخمين لا يقين، ويُعرض كذلك.
func guessChannelLanguage(name: String, group: String?) -> String {
    let text = " " + (name + " " + (group ?? "")).lowercased() + " "
    let rules: [(String, [String])] = [
        ("عربي", ["عرب", "arabic", " ar ", "[ar]", "(ar)", "|ar", "ar:", "bein arabic"]),
        ("إنجليزي", ["english", " en ", "[en]", "(en)", "|en", "eng "]),
        ("فرنسي", ["français", "francais", "french", " fr ", "[fr]", "(fr)"]),
        ("إسباني", ["español", "espanol", "spanish", " es ", "[es]", "(es)"]),
        ("ألماني", ["deutsch", "german", " de ", "[de]", "(de)"]),
        ("تركي", ["türkçe", "turkce", "turkish", " tr ", "[tr]", "(tr)"]),
        ("برتغالي", ["português", "portugues", "portuguese", " pt ", "[pt]"]),
        ("إيطالي", ["italiano", "italian", " it ", "[it]", "(it)"])
    ]
    for (language, needles) in rules {
        if needles.contains(where: { text.contains($0) }) { return language }
    }
    return "غير معروف"
}

/// فلتر صفحة المباريات: الآن/اليوم/القادمة القريبة/الكل.
enum MatchFilter: String, CaseIterable, Identifiable {
    case now
    case today
    case upcoming
    case all

    var id: String { rawValue }
    var title: String {
        switch self {
        case .now: return "الآن"
        case .today: return "اليوم"
        case .upcoming: return "القادمة"
        case .all: return "الكل"
        }
    }
}

/// تطبيع نص لمطابقة الكلمات: حروف صغيرة وتوحيد أشكال عربية شائعة.
private let matchNormalizationReplacements: [(String, String)] = [
    ("ة", "ه"), ("ى", "ي"), ("إ", "ا"), ("أ", "ا"), ("آ", "ا"),
    ("ؤ", "و"), ("ئ", "ي"), ("ـ", ""), ("ً", ""), ("ٌ", ""),
    ("ٍ", ""), ("َ", ""), ("ُ", ""), ("ِ", ""), ("ّ", ""), ("ْ", "")
]

func normalizedForMatch(_ text: String) -> String {
    var value = text.lowercased()
    for (from, to) in matchNormalizationReplacements {
        value = value.replacingOccurrences(of: from, with: to)
    }
    return value
}

/// هل القناة رياضية مرجحة من اسمها وتصنيفها؟ فلتر ذكي متحفظ:
/// علامات رياضية معروفة وكلمات صريحة، دون كلمات عامة وحدها مثل
/// beIN أو Sky أو Fox أو Arena حتى لا تدخل قنوات أفلام وأطفال خطأً.
/// ذاكرة تصنيف رياضي: اسم القناة وتصنيفها لا يتغيران أثناء الجلسة،
/// فلا معنى لإعادة التطبيع ومطابقة عشرات العبارات عند كل إعادة رسم.
/// قفل بسيط لأن الحساب قد يحدث من واجهة أو مهمة خلفية.
private final class SportsChannelCache: @unchecked Sendable {
    static let shared = SportsChannelCache()
    private let lock = NSLock()
    private var values: [String: Bool] = [:]

    func value(for key: String) -> Bool? {
        lock.lock(); defer { lock.unlock() }
        return values[key]
    }

    func store(_ value: Bool, for key: String) {
        lock.lock(); defer { lock.unlock() }
        if values.count > 30000 { values.removeAll(keepingCapacity: true) }
        values[key] = value
    }
}

private let sportsStrongPhrases: [String] = [
        "رياضه", "رياضيه", "رياضي", "سبورت", "كره قدم", "كرة قدم",
        "الدوري", "مباريات", "ملاكمه", "مصارعه", "تنس", "جولف",
        "الكاس", "alkass", "bein sport", "bein sports", "بين سبورت",
        "ad sport", "ad sports", "abu dhabi sport", "dubai sport",
        "sharjah sport", "oman sport", "jordan sport", "saudi sport",
        "kuwait sport", "qatar sport", "bahrain sport",
        "eurosport", "sky sport", "bt sport",
        "fox sport", "nbc sport", "cbs sport", "espn", "dazn",
        "premier sport", "setanta", "arena sport",
        "sportsnet", "sports net", "bein premium", "football",
        "soccer", "basketball", "tennis", "golf", "boxing",
        "formula 1", "motogp", "moto gp", "champions league",
        "premier league", "la liga", "serie a", "bundesliga",
        "world cup", "كاس العالم", "دوري ابطال", "ابطال اوروبا"
]

private let sportsStrongTokens: Set<String> = [
    "ssc", "nba", "nfl", "nhl", "mlb", "ufc", "wwe", "f1",
    "tsn", "sport", "sports", "bein1", "bein2", "bein3", "bein4",
    "bein5", "bein6", "bein7", "bein8", "bein9"
]

func isSportsChannel(name: String, group: String?) -> Bool {
    let key = name + "\u{1}" + (group ?? "")
    if let cached = SportsChannelCache.shared.value(for: key) {
        return cached
    }
    let result = computeIsSportsChannel(name: name, group: group)
    SportsChannelCache.shared.store(result, for: key)
    return result
}

private func computeIsSportsChannel(name: String, group: String?) -> Bool {
    let raw = normalizedForMatch(name + " " + (group ?? ""))
    if sportsStrongPhrases.contains(where: { raw.contains($0) }) {
        return true
    }
    // رموز قصيرة لا تُقبل إلا كلمة كاملة مستقلة.
    let tokens = Set(raw.components(separatedBy: CharacterSet.alphanumerics.inverted)
        .filter { !$0.isEmpty })
    if !tokens.isDisjoint(with: sportsStrongTokens) {
        return true
    }
    // beIN مرقمة مثل "beIN 1" أو "beIN HD 2" قنوات رياضية غالباً،
    // بينما beIN Movies/Kids/Series بلا رقم لا تدخل.
    if tokens.contains("bein"),
       tokens.contains(where: { !$0.isEmpty && $0.allSatisfy { $0.isNumber } }) {
        let nonSports = ["movie", "movies", "film", "kids", "series",
                         "drama", "افلام", "اطفال", "مسلسلات"]
        if !nonSports.contains(where: { raw.contains($0) }) {
            return true
        }
    }
    return false
}
