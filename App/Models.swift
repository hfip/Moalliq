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

    var effectiveVideoDelayMs: Int { videoDelayMs ?? 0 }
    var effectiveAudioDelayMs: Int { audioDelayMs ?? 0 }

    init(id: UUID = UUID(), name: String, videoURL: String, audioURL: String,
         offsetSeconds: Double, videoRef: ChannelRef? = nil, audioRef: ChannelRef? = nil,
         videoDelayMs: Int = 0, audioDelayMs: Int = 0) {
        self.id = id
        self.name = name
        self.videoURL = videoURL
        self.audioURL = audioURL
        self.offsetSeconds = offsetSeconds
        self.videoRef = videoRef
        self.audioRef = audioRef
        self.videoDelayMs = videoDelayMs
        self.audioDelayMs = audioDelayMs
    }
}

/// نوع مصدر القنوات المحفوظ.
enum SourceKind: String, Codable, CaseIterable, Identifiable {
    case xtream
    case m3u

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

    init(id: UUID = UUID(), name: String, kind: SourceKind,
         host: String? = nil, username: String? = nil, playlistURL: String? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.host = host
        self.username = username
        self.playlistURL = playlistURL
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

    var id: String { sourceId.uuidString + "|" + key }
}

/// لقطة قناة مفضلة أو حديثة، محفوظة محلياً بلا أي رابط أو كلمة مرور.
struct SavedChannel: Identifiable, Codable, Equatable {
    var sourceId: UUID
    var channelKey: String
    var name: String
    var group: String?

    var id: String { sourceId.uuidString + "|" + channelKey }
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
func offsetDescription(_ seconds: Double) -> String {
    let value = Int(seconds.rounded())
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
