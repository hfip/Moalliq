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

/// إعداد مباراة محفوظ محلياً: رابطا الفيديو والصوت وإزاحة المزامنة.
struct MatchSetup: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var videoURL: String
    var audioURL: String
    var offsetSeconds: Double

    init(id: UUID = UUID(), name: String, videoURL: String, audioURL: String, offsetSeconds: Double) {
        self.id = id
        self.name = name
        self.videoURL = videoURL
        self.audioURL = audioURL
        self.offsetSeconds = offsetSeconds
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
