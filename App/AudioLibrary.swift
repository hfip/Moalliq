import Foundation
import Security

/// صوت واحد مستخرج من ملف صوتيات رفعه المستخدم من جهازه أو من رابط
/// أدخله بنفسه. الرابط الكامل لا يُعرض في الواجهة أبداً لأنه قد يحمل
/// رمز وصول؛ يُحفظ محلياً فقط داخل مكتبة التطبيق الخاصة ليعاد تشغيله.
struct AudioVoice: Identifiable, Codable, Equatable {
    var id: UUID
    /// رقم الصوت في ملفه بالترتيب، للبحث بالرقم وعرض «صوت 1» عند غياب الاسم.
    var number: Int
    var name: String
    var group: String?
    var language: String?
    /// رابط تشغيل بعيد كما ورد في ملف المستخدم، أو رابط ملف محلي لم
    /// يمكن نسخه. لا يُعرض في الواجهة ولا السجلات.
    var urlString: String?
    /// مسار نسبي داخل مجلد ملفات الصوتيات الخاص بالتطبيق، لملف منسوخ
    /// من جهاز المستخدم يبقى بعد إعادة التشغيل.
    var localRelativePath: String?

    var subtitle: String? {
        let parts = [group, language].compactMap { value -> String? in
            guard let value, !value.isEmpty else { return nil }
            return value
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// رابط التشغيل الفعلي وقت الاستخدام فقط.
    var playbackURL: URL? {
        if let localRelativePath {
            return AudioLibraryStore.filesDirectory
                .appendingPathComponent(localRelativePath)
        }
        guard let urlString else { return nil }
        return URL(string: urlString)
    }
}

/// من أين جاء ملف الصوتيات المستورد.
enum AudioLibraryOrigin: String, Codable {
    case file
    case link

    var title: String {
        switch self {
        case .file: return "ملف من الجهاز"
        case .link: return "رابط ملف صوتيات"
        }
    }
}

/// مكتبة صوتيات مستوردة واحدة: ملف أو رابط قرأه التطبيق واستخرج
/// أصواته بأسمائها، محفوظة محلياً حتى لا يعيد المستخدم الرفع كل مرة.
struct AudioFileLibrary: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var origin: AudioLibraryOrigin
    var importedAt: Date
    var voices: [AudioVoice]
}

/// توكن ملفات الصوتيات الخاص بكل مستخدم: يُحفظ في Keychain فقط،
/// لا في UserDefaults ولا السجلات، ولا تُعرض قيمته في الواجهة أبداً.
enum AudioTokenStore {
    private static let service = "com.moalliq.app.audio-token"
    private static let account = "audio-file-token"

    static func save(_ token: String) {
        delete()
        guard !token.isEmpty, let data = token.data(using: .utf8) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    static func load() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let token = String(data: data, encoding: .utf8),
              !token.isEmpty else {
            return nil
        }
        return token
    }

    static func delete() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

/// تطبيق توكن المستخدم على رابط صوتيات كمعامل استعلام: يُضاف إن لم
/// يوجد، وتُستبدل قيمته الموجودة بتوكن المستخدم إن وُجدت، مع الحفاظ
/// على بقية المعاملات وترميز آمن عبر URLComponents. يُطبَّق على روابط
/// ملفات الصوتيات المستوردة فقط، لا على الاشتراكات أو الصورة.
enum AudioTokenApplier {
    static func apply(to url: URL, token: String?, parameter: String) -> URL {
        guard let token, !token.isEmpty,
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url
        }
        let name = parameter.trimmingCharacters(in: .whitespacesAndNewlines)
        let parameterName = name.isEmpty ? "token" : name
        var items = components.queryItems ?? []
        if let index = items.firstIndex(where: { $0.name == parameterName }) {
            items[index] = URLQueryItem(name: parameterName, value: token)
        } else {
            items.append(URLQueryItem(name: parameterName, value: token))
        }
        components.queryItems = items
        return components.url ?? url
    }
}

enum AudioLibraryError: Error {
    case message(String)
    var text: String {
        switch self {
        case .message(let value): return value
        }
    }
}

/// تخزين مكتبات الصوتيات محلياً في مجلد دعم التطبيق الخاص، والملفات
/// الصوتية المنسوخة من الجهاز في مجلد فرعي بمعرّف كل مكتبة.
enum AudioLibraryStore {
    static var supportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Moalliq", isDirectory: true)
    }

    static var filesDirectory: URL {
        supportDirectory.appendingPathComponent("AudioFiles", isDirectory: true)
    }

    private static var indexURL: URL {
        supportDirectory.appendingPathComponent("audio-libraries.json")
    }

    static func load() -> [AudioFileLibrary] {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([AudioFileLibrary].self,
                                                        from: data) else {
            return []
        }
        return decoded
    }

    static func save(_ libraries: [AudioFileLibrary]) {
        do {
            try FileManager.default.createDirectory(at: supportDirectory,
                                                    withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(libraries)
            try data.write(to: indexURL, options: [.atomic])
        } catch {
            // الحفظ المحلي آمن عند الفشل: تبقى المكتبة في الذاكرة للجلسة.
        }
    }

    static func deleteFiles(for libraryId: UUID) {
        let directory = filesDirectory.appendingPathComponent(libraryId.uuidString,
                                                              isDirectory: true)
        try? FileManager.default.removeItem(at: directory)
    }
}

/// محلل ملفات الصوتيات: قوائم M3U/M3U8 عادية بأسطر #EXTINF، وقوائم
/// HLS رئيسية بمسارات #EXT-X-MEDIA:TYPE=AUDIO. يعمل خارج الخيط
/// الرئيسي عند الاستيراد، وبحدود حجم وعدد معقولة.
enum AudioPlaylistParser {
    static let maxPlaylistBytes = 8_000_000
    static let maxVoices = 5000

    /// فك ترميز نص قائمة: UTF-8 أولاً، ثم UTF-16، ثم Windows-1256
    /// الشائع في القوائم العربية القديمة، ثم Latin-1 أخيراً.
    static func decodeText(_ data: Data) -> String? {
        if let text = String(data: data, encoding: .utf8) { return text }
        if data.count >= 2,
           (data[0] == 0xFF && data[1] == 0xFE) || (data[0] == 0xFE && data[1] == 0xFF),
           let text = String(data: data, encoding: .utf16) {
            return text
        }
        let windowsArabic = String.Encoding(
            rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.windowsArabic.rawValue)))
        if let text = String(data: data, encoding: windowsArabic) { return text }
        return String(data: data, encoding: .isoLatin1)
    }

    /// هل تبدو البيانات قائمة تشغيل نصية؟ بعلامات HLS/M3U في بدايتها.
    static func looksLikePlaylist(_ data: Data) -> Bool {
        let head = data.prefix(65_536)
        guard let text = decodeText(Data(head)) else { return false }
        return text.contains("#EXTM3U") || text.contains("#EXTINF")
            || text.contains("#EXT-X-")
    }

    /// تحليل نص قائمة واستخراج الأصوات بأسمائها. الروابط النسبية تُحل
    /// مقابل رابط الملف أو موقعه المحلي. الاسم الغائب يصبح «صوت N»
    /// برقمه في الترتيب، وكل الأصوات تظهر دون قطع عند أعداد معقولة.
    static func parse(text: String, baseURL: URL?) -> [AudioVoice] {
        var voices: [AudioVoice] = []
        var pendingName: String?
        var pendingGroup: String?
        var sawStreamInf = false
        var sawMediaAudio = false

        func appendVoice(name: String?, group: String?, language: String?,
                         urlString: String?) {
            guard voices.count < maxVoices else { return }
            let number = voices.count + 1
            let cleanName = name?.trimmingCharacters(in: .whitespacesAndNewlines)
            voices.append(AudioVoice(
                id: UUID(),
                number: number,
                name: (cleanName?.isEmpty == false) ? cleanName! : "صوت \(number)",
                group: group,
                language: language,
                urlString: urlString,
                localRelativePath: nil
            ))
        }

        for rawLine in text.components(separatedBy: .newlines) {
            if voices.count >= maxVoices { break }
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty { continue }

            if line.hasPrefix("#EXT-X-MEDIA:") {
                let attrs = attributes(in: String(line.dropFirst("#EXT-X-MEDIA:".count)))
                guard attrs["TYPE"]?.uppercased() == "AUDIO" else { continue }
                sawMediaAudio = true
                let uri = attrs["URI"]
                let resolved = uri.flatMap { resolve($0, baseURL: baseURL) }
                    ?? baseURL?.absoluteString
                appendVoice(name: attrs["NAME"],
                            group: attrs["GROUP-ID"],
                            language: attrs["LANGUAGE"],
                            urlString: resolved)
                continue
            }

            if line.hasPrefix("#EXT-X-STREAM-INF") {
                // سطر المتغير التالي بث فيديو غالباً، لا صوت تعليق.
                sawStreamInf = true
                pendingName = nil
                pendingGroup = nil
                continue
            }

            if line.hasPrefix("#EXTINF") {
                // الخصائص بعد أول مسافة؛ ما قبلها «#EXTINF:المدة».
                let attrText = line.firstIndex(of: " ").map {
                    String(line[line.index(after: $0)...])
                } ?? ""
                let attrs = attributes(in: attrText)
                pendingName = nameAfterComma(in: line) ?? attrs["tvg-name"]
                pendingGroup = attrs["group-title"]
                sawStreamInf = false
                continue
            }

            if line.hasPrefix("#") { continue }

            // سطر رابط: صوت إن سبقه #EXTINF، أو رابط مجرد في قائمة
            // بسيطة. متغيرات HLS بعد #EXT-X-STREAM-INF تُتخطى، وكذلك
            // الروابط المجردة إن وُجدت مسارات صوت صريحة في القائمة.
            if sawStreamInf {
                sawStreamInf = false
                continue
            }
            if pendingName == nil, pendingGroup == nil, sawMediaAudio {
                continue
            }
            appendVoice(name: pendingName, group: pendingGroup, language: nil,
                        urlString: resolve(line, baseURL: baseURL) ?? line)
            pendingName = nil
            pendingGroup = nil
        }
        return voices
    }

    /// حل رابط نسبي مقابل رابط/موقع ملف القائمة، مع إبقاء المطلق كما هو.
    static func resolve(_ value: String, baseURL: URL?) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let baseURL,
           let resolved = URL(string: trimmed, relativeTo: baseURL)?.absoluteURL {
            return resolved.absoluteString
        }
        return URL(string: trimmed)?.absoluteString ?? trimmed
    }

    /// الاسم بعد أول فاصلة خارج علامات الاقتباس في سطر #EXTINF،
    /// حتى لا تقطع فاصلة داخل خاصية مقتبسة الاسم خطأً.
    static func nameAfterComma(in line: String) -> String? {
        var inQuotes = false
        var index = line.startIndex
        while index < line.endIndex {
            let character = line[index]
            if character == "\"" {
                inQuotes.toggle()
            } else if character == ",", !inQuotes {
                let name = String(line[line.index(after: index)...])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return name.isEmpty ? nil : name
            }
            index = line.index(after: index)
        }
        return nil
    }

    /// خصائص بصيغة KEY="value" أو KEY=value، مع احترام الفواصل داخل
    /// القيم المقتبسة. المفاتيح تُحفظ كما وردت، والمقارنة عند الحاجة.
    static func attributes(in text: String) -> [String: String] {
        var result: [String: String] = [:]
        var index = text.startIndex

        func skipSeparators() {
            while index < text.endIndex,
                  text[index] == " " || text[index] == "," || text[index] == "\t" {
                index = text.index(after: index)
            }
        }

        while index < text.endIndex {
            skipSeparators()
            guard index < text.endIndex else { break }

            var key = ""
            while index < text.endIndex, text[index] != "=", text[index] != ",",
                  text[index] != " " {
                key.append(text[index])
                index = text.index(after: index)
            }
            guard index < text.endIndex, text[index] == "=", !key.isEmpty else {
                // جزء بلا قيمة: تخطَّ حتى الفاصلة التالية خارج الاقتباس.
                var inQuotes = false
                while index < text.endIndex {
                    if text[index] == "\"" { inQuotes.toggle() }
                    if text[index] == ",", !inQuotes { break }
                    index = text.index(after: index)
                }
                continue
            }
            index = text.index(after: index) // =

            var value = ""
            if index < text.endIndex, text[index] == "\"" {
                index = text.index(after: index)
                while index < text.endIndex, text[index] != "\"" {
                    value.append(text[index])
                    index = text.index(after: index)
                }
                if index < text.endIndex {
                    index = text.index(after: index) // علامة الإغلاق
                }
            } else {
                while index < text.endIndex, text[index] != "," {
                    value.append(text[index])
                    index = text.index(after: index)
                }
            }
            let cleanKey = key.trimmingCharacters(in: .whitespaces)
            let cleanValue = value.trimmingCharacters(in: .whitespaces)
            if !cleanKey.isEmpty {
                result[cleanKey] = cleanValue
                // نسخة بمفتاح صغير الحروف لخصائص M3U مثل tvg-name.
                result[cleanKey.lowercased()] = cleanValue
            }
        }
        return result
    }
}

/// استيراد ملف صوتيات من الجهاز أو رابط يدخله المستخدم. كل العمل
/// الثقيل (قراءة، نسخ، تحليل، جلب) خارج الخيط الرئيسي.
enum AudioLibraryImporter {
    private static let audioExtensions: Set<String> = [
        "mp3", "m4a", "aac", "wav", "caf", "aiff", "aif", "flac", "ogg", "opus"
    ]
    private static let playlistExtensions: Set<String> = ["m3u", "m3u8", "txt"]
    private static let maxAudioFileBytes = 200_000_000

    /// استيراد ملف اختاره المستخدم من جهازه: قائمة تُحلَّل لأصواتها،
    /// وملف صوتي مفرد يُنسخ لمجلد التطبيق ويصبح صوتاً واحداً باسمه.
    static func importFile(from url: URL) throws -> AudioFileLibrary {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let fileName = url.lastPathComponent
        let baseName = url.deletingPathExtension().lastPathComponent
        let libraryName = baseName.isEmpty ? "ملف صوتيات" : baseName
        let ext = url.pathExtension.lowercased()
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0

        if audioExtensions.contains(ext) {
            guard size <= maxAudioFileBytes else {
                throw AudioLibraryError.message(
                    "الملف الصوتي أكبر من الحد المسموح (200 ميغابايت). جرّب ملفاً أصغر.")
            }
            let libraryId = UUID()
            let relative = try copyIntoLibrary(source: url, libraryId: libraryId,
                                               preferredName: fileName)
            let voice = AudioVoice(
                id: UUID(), number: 1,
                name: baseName.isEmpty ? "صوت 1" : baseName,
                group: nil, language: nil,
                urlString: nil, localRelativePath: relative)
            return AudioFileLibrary(id: libraryId, name: libraryName, origin: .file,
                                    importedAt: Date(), voices: [voice])
        }

        if playlistExtensions.contains(ext) || size <= AudioPlaylistParser.maxPlaylistBytes {
            guard size <= AudioPlaylistParser.maxPlaylistBytes else {
                throw AudioLibraryError.message(
                    "ملف القائمة أكبر من الحد المسموح (8 ميغابايت). جرّب ملفاً أصغر.")
            }
            let data: Data
            do {
                data = try Data(contentsOf: url)
            } catch {
                throw AudioLibraryError.message(
                    "تعذّرت قراءة الملف من الجهاز. تأكد أنه متاح ثم حاول مرة أخرى.")
            }
            guard AudioPlaylistParser.looksLikePlaylist(data)
                    || playlistExtensions.contains(ext) else {
                throw AudioLibraryError.message(
                    "هذا الملف ليس قائمة صوتيات (M3U/M3U8) ولا ملفاً صوتياً مدعوماً.")
            }
            guard let text = AudioPlaylistParser.decodeText(data) else {
                throw AudioLibraryError.message(
                    "تعذّرت قراءة نص القائمة. تأكد أنها ملف M3U نصي بترميز UTF-8 أو عربي.")
            }
            let libraryId = UUID()
            var voices = AudioPlaylistParser.parse(text: text, baseURL: url)
            guard !voices.isEmpty else {
                throw AudioLibraryError.message(
                    "لم أجد أصواتاً في هذا الملف. تأكد أنه قائمة M3U فيها أسطر #EXTINF وروابط، أو قائمة HLS فيها مسارات صوت.")
            }
            // ملفات محلية مرجعية بجانب القائمة: انسخ ما يمكن قراءته
            // لمجلد التطبيق حتى يبقى بعد إعادة التشغيل.
            for index in voices.indices {
                guard let urlString = voices[index].urlString,
                      let voiceURL = URL(string: urlString), voiceURL.isFileURL else {
                    continue
                }
                if let relative = try? copyIntoLibrary(
                    source: voiceURL, libraryId: libraryId,
                    preferredName: voiceURL.lastPathComponent) {
                    voices[index].localRelativePath = relative
                    voices[index].urlString = nil
                }
            }
            return AudioFileLibrary(id: libraryId, name: libraryName, origin: .file,
                                    importedAt: Date(), voices: voices)
        }

        throw AudioLibraryError.message(
            "هذا الملف ليس قائمة صوتيات (M3U/M3U8) ولا ملفاً صوتياً مدعوماً.")
    }

    /// استيراد رابط ملف صوتيات أدخله المستخدم: يُجلب وقت الاستيراد
    /// ويُحلَّل، ولا يُعرض رابطه الكامل في الواجهة بعدها.
    static func importLink(from url: URL, token: String? = nil,
                           tokenParameter: String = "token") async throws -> AudioFileLibrary {
        // توكن المستخدم يُطبَّق على رابط الملف قبل جلبه، فيقرأه الخادم
        // ويعمل؛ ولا يُعرض الرابط الناتج في أي مكان.
        let fetchURL = AudioTokenApplier.apply(to: url, token: token,
                                               parameter: tokenParameter)
        var request = URLRequest(url: fetchURL)
        request.timeoutInterval = 25
        request.setValue("Moalliq/3.1.4", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw AudioLibraryError.message(
                "تعذّر جلب ملف الصوتيات من الرابط. تأكد من اتصالك ومن صحة الرابط ثم حاول مرة أخرى.")
        }
        if let http = response as? HTTPURLResponse,
           !(200...299).contains(http.statusCode) {
            throw AudioLibraryError.message(
                "تعذّر جلب ملف الصوتيات (رد الخادم \(http.statusCode)). تأكد من الرابط وحاول مرة أخرى.")
        }
        guard data.count <= AudioPlaylistParser.maxPlaylistBytes else {
            throw AudioLibraryError.message(
                "ملف الصوتيات أكبر من الحد المسموح (8 ميغابايت). جرّب ملفاً أصغر.")
        }

        let baseName = url.deletingPathExtension().lastPathComponent
            .removingPercentEncoding ?? url.deletingPathExtension().lastPathComponent
        let libraryName = baseName.isEmpty ? "ملف صوتيات" : baseName

        // رابط صوت مباشر لا قائمة: صوت واحد باسمه.
        if audioExtensions.contains(url.pathExtension.lowercased()),
           !AudioPlaylistParser.looksLikePlaylist(data) {
            let voice = AudioVoice(
                id: UUID(), number: 1,
                name: baseName.isEmpty ? "صوت 1" : baseName,
                group: nil, language: nil,
                urlString: url.absoluteString, localRelativePath: nil)
            return AudioFileLibrary(id: UUID(), name: libraryName, origin: .link,
                                    importedAt: Date(), voices: [voice])
        }

        guard let text = AudioPlaylistParser.decodeText(data) else {
            throw AudioLibraryError.message(
                "تعذّرت قراءة ملف الصوتيات من الرابط. تأكد أنه ملف M3U/M3U8 نصي.")
        }
        let voices = AudioPlaylistParser.parse(text: text, baseURL: fetchURL)
        guard !voices.isEmpty else {
            throw AudioLibraryError.message(
                "لم أجد أصواتاً في ملف الرابط. تأكد أنه قائمة M3U فيها أسطر #EXTINF وروابط، أو قائمة HLS فيها مسارات صوت.")
        }
        return AudioFileLibrary(id: UUID(), name: libraryName, origin: .link,
                                importedAt: Date(), voices: voices)
    }

    /// نسخ ملف من جهاز المستخدم إلى مجلد مكتبته الخاص بالتطبيق.
    /// يعيد المسار النسبي داخل مجلد ملفات الصوتيات.
    private static func copyIntoLibrary(source: URL, libraryId: UUID,
                                        preferredName: String) throws -> String {
        let directory = AudioLibraryStore.filesDirectory
            .appendingPathComponent(libraryId.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory,
                                                withIntermediateDirectories: true)
        let safeName = preferredName.isEmpty ? "audio" : preferredName
        var destination = directory.appendingPathComponent(safeName)
        var counter = 2
        while FileManager.default.fileExists(atPath: destination.path) {
            let stem = (safeName as NSString).deletingPathExtension
            let ext = (safeName as NSString).pathExtension
            let candidate = ext.isEmpty ? "\(stem)-\(counter)" : "\(stem)-\(counter).\(ext)"
            destination = directory.appendingPathComponent(candidate)
            counter += 1
        }
        try FileManager.default.copyItem(at: source, to: destination)
        return "\(libraryId.uuidString)/\(destination.lastPathComponent)"
    }
}

@MainActor
extension MatchEngine {
    /// مكتبة صوتيات مستوردة بالمعرّف، لعرض أصواتها في ورقة التبديل.
    func audioLibrary(id: UUID?) -> AudioFileLibrary? {
        guard let id else { return nil }
        return audioLibraries.first(where: { $0.id == id })
    }

    /// رفع ملف صوتيات من الجهاز: قراءة ونسخ وتحليل خارج الخيط الرئيسي.
    func importAudioFile(from url: URL) {
        guard !isImportingAudioFile else { return }
        isImportingAudioFile = true
        audioFileMessage = nil
        Task {
            defer { isImportingAudioFile = false }
            do {
                let library = try await Task.detached(priority: .userInitiated) {
                    try AudioLibraryImporter.importFile(from: url)
                }.value
                addAudioLibrary(library)
            } catch let error as AudioLibraryError {
                audioFileMessage = error.text
            } catch {
                audioFileMessage = "تعذّر استيراد ملف الصوتيات. تأكد من الملف ثم حاول مرة أخرى."
            }
        }
    }

    /// استيراد رابط ملف صوتيات أدخله المستخدم بنفسه.
    func importAudioLink(_ link: String) {
        let trimmed = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            audioFileMessage = "رابط ملف الصوتيات غير صالح. الصق رابط M3U/M3U8 يبدأ بـ http أو https."
            return
        }
        guard !isImportingAudioFile else { return }
        isImportingAudioFile = true
        audioFileMessage = nil
        Task {
            defer { isImportingAudioFile = false }
            do {
                let library = try await AudioLibraryImporter.importLink(
                    from: url, token: AudioTokenStore.load(),
                    tokenParameter: audioTokenParameterName)
                addAudioLibrary(library)
            } catch let error as AudioLibraryError {
                audioFileMessage = error.text
            } catch {
                audioFileMessage = "تعذّر استيراد ملف الصوتيات من الرابط. حاول مرة أخرى."
            }
        }
    }

    private func addAudioLibrary(_ library: AudioFileLibrary) {
        // استيراد الملف نفسه من جديد يستبدل نسخته القديمة بالاسم نفسه.
        let replaced = audioLibraries.filter {
            $0.name == library.name && $0.origin == library.origin
        }
        for old in replaced {
            AudioLibraryStore.deleteFiles(for: old.id)
        }
        audioLibraries.removeAll {
            $0.name == library.name && $0.origin == library.origin
        }
        audioLibraries.insert(library, at: 0)
        AudioLibraryStore.save(audioLibraries)
        audioFileMessage = "تم استيراد «\(library.name)»: \(library.voices.count) صوتاً. اختر صوتاً لتشغيله تعليقاً."
    }

    /// حفظ توكن الصوتيات الخاص بالمستخدم في Keychain فقط.
    func saveAudioToken(_ token: String) {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            audioFileMessage = "الصق توكنك الخاص أولاً ثم احفظه."
            return
        }
        AudioTokenStore.save(trimmed)
        setHasAudioToken(AudioTokenStore.load() != nil)
        audioFileMessage = hasAudioToken
            ? "حُفظ توكنك في Keychain. سيُطبَّق على روابط ملفات الصوتيات عند جلبها وتشغيل أصواتها."
            : "تعذّر حفظ التوكن في Keychain. حاول مرة أخرى."
    }

    /// حذف توكن الصوتيات من Keychain.
    func deleteAudioToken() {
        AudioTokenStore.delete()
        setHasAudioToken(false)
        audioFileMessage = "حُذف توكن الصوتيات من هذا الجهاز."
    }

    /// اسم معامل التوكن في الرابط (افتراضياً token)، قابل للتعديل
    /// إن كان مصدر ملفاتك يستخدم اسماً آخر. الاسم وحده يُحفظ في
    /// الإعدادات، لا قيمة التوكن.
    func setAudioTokenParameterName(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        setAudioTokenParameterNameValue(trimmed.isEmpty ? "token" : trimmed)
        userDefaults.set(audioTokenParameterName,
                         forKey: "moalliq.audioTokenParameterName")
    }

    /// حذف مكتبة صوتيات محفوظة وملفاتها المنسوخة من الجهاز.
    func deleteAudioLibrary(_ library: AudioFileLibrary) {
        audioLibraries.removeAll { $0.id == library.id }
        AudioLibraryStore.deleteFiles(for: library.id)
        AudioLibraryStore.save(audioLibraries)
        if selectedAudioLibraryName == library.name, hasAudio {
            closeStream(kind: .audio)
            setSelectedAudioLibraryName(nil)
        }
        audioFileMessage = "حُذفت مكتبة «\(library.name)» من هذا الجهاز."
    }

    /// تبديل الصوت لصوت من ملف صوتيات أثناء تشغيل الصورة على
    /// الاشتراك الأول: الصوت فقط يُبدَّل، السابق يُغلق، وتُعاد
    /// المزامنة، والصورة لا تتوقف ولا يتغير اختيارها. رابط الصوت
    /// لا يدخل آخر الروابط حتى لا يظهر إن حمل رمز وصول.
    @discardableResult
    func switchAudio(to voice: AudioVoice, in library: AudioFileLibrary) -> Bool {
        guard let url = voice.playbackURL else {
            audioFileMessage = "هذا الصوت بلا رابط تشغيل صالح في ملفه."
            return false
        }
        let wasPlaying = isPlaying
        // توكن المستخدم يُطبَّق على رابط الصوت المستخرج وقت التشغيل:
        // يُضاف أو تُستبدل قيمته القديمة، ولا يمس روابط الاشتراكات
        // أو الصورة، ولا يدخل آخر الروابط.
        let playURL = AudioTokenApplier.apply(
            to: url, token: AudioTokenStore.load(),
            parameter: audioTokenParameterName)
        let loaded = load(kind: .audio, urlString: playURL.absoluteString,
                          name: voice.name, rememberLink: false, ref: nil,
                          sourceLabel: "ملف صوتيات «\(library.name)»") { [weak self] in
            guard wasPlaying else { return }
            self?.reapplyOffsetAfterAudioSwitch()
        }
        if loaded {
            audioFileMessage = nil
        }
        return loaded
    }
}
