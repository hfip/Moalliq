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
    /// نوع محتوى الصوت كما أعلنه الخادم عند الاستيراد إن عُرف،
    /// تلميحاً لمشغّل iOS مع بث بلا امتداد في رابطه. لا يُعرض.
    var mimeType: String? = nil

    private enum CodingKeys: String, CodingKey {
        case id, number, name, group, language
        case urlString, localRelativePath, mimeType
    }

    init(id: UUID, number: Int, name: String, group: String? = nil,
         language: String? = nil, urlString: String? = nil,
         localRelativePath: String? = nil, mimeType: String? = nil) {
        self.id = id
        self.number = number
        self.name = name
        self.group = group
        self.language = language
        self.urlString = urlString
        self.localRelativePath = localRelativePath
        self.mimeType = mimeType
    }

    /// توافق رجعي: مكتبة من 3.1.4/3.1.5 أو ملف تالف جزئياً لا يمنع
    /// الإقلاع؛ الحقول الناقصة تأخذ قيماً آمنة والمسارات المشبوهة تُرفض.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? container.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        let rawNumber = (try? container.decodeIfPresent(Int.self, forKey: .number)) ?? 1
        number = min(max(rawNumber, 1), 100_000)
        let rawName = (try? container.decodeIfPresent(String.self, forKey: .name)) ?? ""
        name = rawName.isEmpty ? "صوت \(number)" : String(rawName.prefix(300))
        group = try? container.decodeIfPresent(String.self, forKey: .group)
        language = try? container.decodeIfPresent(String.self, forKey: .language)
        urlString = try? container.decodeIfPresent(String.self, forKey: .urlString)
        let rawPath = try? container.decodeIfPresent(String.self, forKey: .localRelativePath)
        if let rawPath, !rawPath.isEmpty, !rawPath.hasPrefix("/"),
           !rawPath.split(separator: "/").contains("..") {
            localRelativePath = rawPath
        } else {
            localRelativePath = nil
        }
        mimeType = try? container.decodeIfPresent(String.self, forKey: .mimeType)
    }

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
    case pasted

    init(from decoder: Decoder) throws {
        let raw = try? decoder.singleValueContainer().decode(String.self)
        self = AudioLibraryOrigin(rawValue: raw ?? "") ?? .file
    }

    var title: String {
        switch self {
        case .file: return "ملف من الجهاز"
        case .link: return "رابط ملف صوتيات"
        case .pasted: return "محتوى ملصوق"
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

    private enum CodingKeys: String, CodingKey {
        case id, name, origin, importedAt, voices
    }

    init(id: UUID, name: String, origin: AudioLibraryOrigin,
         importedAt: Date, voices: [AudioVoice]) {
        self.id = id
        self.name = name
        self.origin = origin
        self.importedAt = importedAt
        self.voices = voices
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? container.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        let rawName = (try? container.decodeIfPresent(String.self, forKey: .name)) ?? ""
        name = rawName.isEmpty ? "مكتبة صوتيات" : String(rawName.prefix(300))
        origin = (try? container.decodeIfPresent(AudioLibraryOrigin.self, forKey: .origin)) ?? .file
        importedAt = (try? container.decodeIfPresent(Date.self, forKey: .importedAt)) ?? Date()
        // فك عنصر بعنصر: صوت تالف واحد لا يضيّع المكتبة ولا يكرش.
        let rawVoices = (try? container.decodeIfPresent(
            [LossyDecodable<AudioVoice>].self, forKey: .voices)) ?? []
        var seen: Set<UUID> = []
        voices = Array(rawVoices.compactMap { $0.value }.prefix(5000)).map { voice in
            var voice = voice
            if seen.contains(voice.id) { voice.id = UUID() }
            seen.insert(voice.id)
            return voice
        }
    }
}

/// غلاف فك ترميز متسامح: العنصر التالف يصبح nil بدل إفشال المصفوفة كلها.
struct LossyDecodable<Value: Decodable>: Decodable {
    var value: Value?
    init(from decoder: Decoder) throws {
        value = try? Value(from: decoder)
    }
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
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
            // iCloud Keychain فقط: لا يمر السر بـ KVS/CloudKit أبداً.
            kSecAttrSynchronizable as String: UserDefaults.standard
                .object(forKey: "moalliq.cloudSyncEnabled") == nil
                || UserDefaults.standard.bool(forKey: "moalliq.cloudSyncEnabled")
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    static func load() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              data.count <= 4096,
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
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny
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

    /// إزالة معامل التوكن من رابط سيُحفظ محلياً، إن كان توكن خانة
    /// التوكن سيُطبَّق عند التشغيل؛ حتى لا تُحفظ نسخة قديمة منه ولا
    /// يُطبَّق مرتين. بلا توكن محفوظ يبقى الرابط كما أدخله المستخدم.
    static func strip(from url: URL, parameter: String) -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.queryItems else {
            return url
        }
        let name = parameter.trimmingCharacters(in: .whitespacesAndNewlines)
        let parameterName = name.isEmpty ? "token" : name
        let kept = items.filter { $0.name != parameterName }
        components.queryItems = kept.isEmpty ? nil : kept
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
        // حد حجم وقراءة متسامحة عنصراً بعنصر: ملف قديم أو تالف أو
        // ضخم لا يمنع فتح التطبيق أبداً، والأسوأ مكتبة فارغة.
        let size = (try? indexURL.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        guard size > 0, size <= 20_000_000,
              let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode(
                [LossyDecodable<AudioFileLibrary>].self, from: data) else {
            return []
        }
        var seen: Set<UUID> = []
        return Array(decoded.compactMap { $0.value }.prefix(200)).map { library in
            var library = library
            if seen.contains(library.id) { library.id = UUID() }
            seen.insert(library.id)
            return library
        }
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
                name: (cleanName?.isEmpty == false) ? (cleanName ?? "صوت \(number)") : "صوت \(number)",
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


/// نتيجة فحص خفيف لرابط صوتيات: أول جزء من البيانات فقط إن كان
/// بثاً، أو القائمة كاملة إن كانت قائمة نصية ضمن الحد.
struct LinkProbeResult {
    var data: Data
    var response: URLResponse
    /// توقف الفحص مبكراً لأن البيانات بث لا قائمة، فلم ننزّل البث كله.
    var truncated: Bool
}

/// جالب فحص بحدود: يقرأ نوع المحتوى وأول جزء، ويتوقف فوراً إن كان
/// صوتاً مفرداً، ويكمل فقط إن بدت البيانات قائمة تشغيل. هذا يمنع
/// تنزيل بث حي لا نهائي عند استيراد رابط صوت واحد.
final class LinkProbeFetcher: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()
    private var response: URLResponse?
    private var continuation: CheckedContinuation<LinkProbeResult, Error>?
    private var finished = false
    private var session: URLSession?

    private static let decisionBytes = 65_536

    static func fetch(request: URLRequest) async throws -> LinkProbeResult {
        let fetcher = LinkProbeFetcher()
        return try await withCheckedThrowingContinuation { continuation in
            fetcher.begin(request: request, continuation: continuation)
        }
    }

    private func begin(request: URLRequest,
                       continuation: CheckedContinuation<LinkProbeResult, Error>) {
        lock.lock()
        self.continuation = continuation
        lock.unlock()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 30
        let session = URLSession(configuration: configuration,
                                 delegate: self, delegateQueue: nil)
        self.session = session
        session.dataTask(with: request).resume()
    }

    private func finish(truncated: Bool, error: Error? = nil) {
        lock.lock()
        guard !finished else { lock.unlock(); return }
        finished = true
        let continuation = self.continuation
        self.continuation = nil
        let data = self.data
        let response = self.response
        lock.unlock()
        session?.invalidateAndCancel()
        session = nil
        if let error {
            continuation?.resume(throwing: error)
        } else if let response {
            continuation?.resume(returning: LinkProbeResult(
                data: data, response: response, truncated: truncated))
        } else {
            continuation?.resume(throwing: URLError(.badServerResponse))
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask,
                    didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        lock.lock()
        self.response = response
        lock.unlock()
        let contentType = response.mimeType?.lowercased() ?? ""
        // نوع صوتي صريح: بث مفرد، لا حاجة لتنزيل أي بيانات.
        if contentType.hasPrefix("audio/"), !contentType.contains("mpegurl") {
            completionHandler(.cancel)
            finish(truncated: true)
            return
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask,
                    didReceive chunk: Data) {
        lock.lock()
        data.append(chunk)
        let current = data
        let contentType = response?.mimeType?.lowercased() ?? ""
        lock.unlock()

        if current.count > AudioPlaylistParser.maxPlaylistBytes {
            // أكبر من حد القائمة: إن لم تكن قائمة فهو بث مفرد.
            finish(truncated: !AudioPlaylistParser.looksLikePlaylist(current))
            return
        }
        guard current.count >= Self.decisionBytes else { return }
        let isPlaylist = AudioPlaylistParser.looksLikePlaylist(current)
            || contentType.contains("mpegurl")
        if !isPlaylist {
            // أول 64 كيلوبايت بلا علامات قائمة: بث صوت مفرد غالباً،
            // نتوقف هنا بدل تنزيل بث حي بلا نهاية.
            finish(truncated: true)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    didCompleteWithError error: Error?) {
        if let error {
            // إلغاؤنا المبكر بعد قرار البث المفرد ليس فشلاً.
            lock.lock()
            let alreadyFinished = finished
            lock.unlock()
            if alreadyFinished { return }
            finish(truncated: false, error: error)
        } else {
            finish(truncated: false)
        }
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

    /// استيراد محتوى قائمة لصقه المستخدم نصاً، بديلاً احتياطياً إن
    /// تعذر منتقي الملفات. المحتوى نفسه لا يُحفظ ولا يُسجل، فقط
    /// الأصوات المستخرجة بروابطها محلياً كما في استيراد الملف.
    static func importPastedText(_ text: String, name: String) throws -> AudioFileLibrary {
        let data = Data(text.utf8)
        guard data.count <= AudioPlaylistParser.maxPlaylistBytes else {
            throw AudioLibraryError.message(
                "المحتوى الملصوق أكبر من الحد المسموح (8 ميغابايت).")
        }
        let voices = AudioPlaylistParser.parse(text: text, baseURL: nil)
        guard !voices.isEmpty else {
            throw AudioLibraryError.message(
                "لم أجد أصواتاً في المحتوى الملصوق. الصق محتوى ملف M3U كاملاً بأسطر #EXTINF وروابط الأصوات.")
        }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return AudioFileLibrary(
            id: UUID(),
            name: cleanName.isEmpty ? "صوتيات ملصوقة" : cleanName,
            origin: .pasted, importedAt: Date(), voices: voices)
    }

    /// استيراد رابط أدخله المستخدم: قد يكون قائمة صوتيات M3U/M3U8
    /// فيها أصوات كثيرة، أو رابط بث صوت مفرد بلا امتداد مع معامل
    /// توكن في استعلامه. لا ننزّل البث كله: نفحص نوع المحتوى وأول
    /// جزء خفيف فقط، فإن كان قائمة حلّلناها، وإن كان بثاً مفرداً
    /// قبلناه صوتاً واحداً بدل محاولة قراءته قائمة حتى المهلة.
    static func importLink(from url: URL, token: String? = nil,
                           tokenParameter: String = "token") async throws -> AudioFileLibrary {
        // توكن المستخدم يُطبَّق على الرابط قبل فحصه، فيقرأه الخادم
        // ويعمل؛ ولا يُعرض الرابط الناتج في أي مكان.
        let fetchURL = AudioTokenApplier.apply(to: url, token: token,
                                               parameter: tokenParameter)
        var request = URLRequest(url: fetchURL)
        request.timeoutInterval = 20
        request.setValue("Moalliq/3.3.1", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.apple.mpegurl, audio/*, text/plain, */*",
                         forHTTPHeaderField: "Accept")

        ProblemLog.shared.log("استيراد رابط صوتيات",
                              "بدء فحص رابط من مضيف \(ProblemLog.hostOnly(url))")
        let probe: LinkProbeResult
        do {
            probe = try await LinkProbeFetcher.fetch(request: request)
        } catch {
            ProblemLog.shared.log("استيراد رابط صوتيات",
                                  "فشل الوصول لمضيف \(ProblemLog.hostOnly(url)): \(ProblemLog.errorCode(error))")
            throw AudioLibraryError.message(
                "تعذّر الوصول إلى رابط الصوتيات. تأكد من اتصالك ومن صحة الرابط ثم حاول مرة أخرى.")
        }

        if let http = probe.response as? HTTPURLResponse {
            ProblemLog.shared.log(
                "استيراد رابط صوتيات",
                "رد مضيف \(ProblemLog.hostOnly(url)): HTTP \(http.statusCode)، نوع المحتوى \(probe.response.mimeType ?? "غير معلن")، بايتات الفحص \(probe.data.count)")
        }
        if let http = probe.response as? HTTPURLResponse,
           !(200...299).contains(http.statusCode) {
            if http.statusCode == 401 || http.statusCode == 403 {
                throw AudioLibraryError.message(
                    "رفض الخادم الرابط (\(http.statusCode)): التوكن على الأرجح مرفوض أو منتهٍ أو غير موجود. ضع توكنك الصحيح في خانة التوكن ثم أعد الاستيراد، أو تأكد أن الرابط نفسه يحمل توكناً صالحاً.")
            }
            if http.statusCode == 404 || http.statusCode == 410 {
                throw AudioLibraryError.message(
                    "لم يجد الخادم هذا الرابط (\(http.statusCode)). تأكد من الرابط كاملاً ثم حاول مرة أخرى.")
            }
            throw AudioLibraryError.message(
                "تعذّر جلب رابط الصوتيات (رد الخادم \(http.statusCode)). تأكد من الرابط وحاول مرة أخرى.")
        }

        let contentType = probe.response.mimeType?.lowercased() ?? ""
        let ext = url.pathExtension.lowercased()
        let data = probe.data
        let isPlaylist = AudioPlaylistParser.looksLikePlaylist(data)
            || contentType.contains("mpegurl")
            || ext == "m3u" || ext == "m3u8"

        // بث صوت مفرد: نوع محتوى صوتي، أو بيانات صوتية معروفة، أو
        // فحص توقف مبكراً لأن البيانات ليست قائمة. يُقبل صوتاً واحداً.
        let isAudioStream = contentType.hasPrefix("audio/")
            || audioExtensions.contains(ext)
            || looksLikeAudioData(data)
            || (probe.truncated && !isPlaylist)
        if isAudioStream, !AudioPlaylistParser.looksLikePlaylist(data) {
            return singleVoiceLibrary(from: url, token: token,
                                      tokenParameter: tokenParameter,
                                      mimeType: contentType.isEmpty ? nil : contentType)
        }

        if contentType.contains("text/html"), !isPlaylist {
            throw AudioLibraryError.message(
                "أعاد الرابط صفحة ويب لا قائمة صوتيات ولا بثاً صوتياً. قد يكون التوكن مرفوضاً أو منتهياً، أو الرابط صفحة تسجيل دخول؛ ضع توكنك في خانة التوكن أو جرّب رابط الملف المباشر.")
        }
        guard data.count <= AudioPlaylistParser.maxPlaylistBytes else {
            throw AudioLibraryError.message(
                "ملف الصوتيات أكبر من الحد المسموح (8 ميغابايت). جرّب ملفاً أصغر.")
        }
        guard let text = AudioPlaylistParser.decodeText(data) else {
            throw AudioLibraryError.message(
                "تعذّرت قراءة ملف الصوتيات من الرابط. تأكد أنه ملف M3U/M3U8 نصي، أو رابط بث صوت مفرد.")
        }
        // الروابط النسبية تُحل مقابل الرابط الأصلي لا رابط الفحص
        // المحمّل بالتوكن، حتى لا يُحفظ التوكن داخل كل صوت ولا
        // يُطبَّق مرتين عند التشغيل.
        let voices = AudioPlaylistParser.parse(text: text, baseURL: url)
        guard !voices.isEmpty else {
            throw AudioLibraryError.message(
                "لم أجد أصواتاً في ملف الرابط. تأكد أنه قائمة M3U فيها أسطر #EXTINF وروابط، أو قائمة HLS فيها مسارات صوت، أو رابط بث صوت مفرد.")
        }
        let baseName = url.deletingPathExtension().lastPathComponent
            .removingPercentEncoding ?? url.deletingPathExtension().lastPathComponent
        return AudioFileLibrary(
            id: UUID(),
            name: baseName.isEmpty ? "ملف صوتيات" : baseName,
            origin: .link, importedAt: Date(), voices: voices)
    }

    /// مكتبة صوت واحد من رابط بث مفرد بلا امتداد غالباً. الاسم من
    /// آخر مقطع في المسار: رقم يصبح «صوت N»، وغيره يبقى كما هو.
    private static func singleVoiceLibrary(from url: URL, token: String?,
                                           tokenParameter: String,
                                           mimeType: String?) -> AudioFileLibrary {
        let last = url.lastPathComponent.removingPercentEncoding
            ?? url.lastPathComponent
        let stem = url.deletingPathExtension().lastPathComponent
            .removingPercentEncoding ?? last
        let isNumeric = !stem.isEmpty && stem.allSatisfy { $0.isNumber }
        let voiceName = isNumeric ? "صوت \(stem)"
            : (stem.isEmpty ? "صوت 1" : stem)
        // إن كان توكن خانة التوكن سيُطبَّق عند التشغيل، لا نحفظ
        // نسخة منه داخل الرابط المخزن؛ وإن لم يوجد بقي الرابط كما
        // أدخله المستخدم محلياً حتى يعمل بتوكنه المدمج.
        let storedURL = (token?.isEmpty == false)
            ? AudioTokenApplier.strip(from: url, parameter: tokenParameter)
            : url
        let voice = AudioVoice(
            id: UUID(), number: 1, name: voiceName,
            group: nil, language: nil,
            urlString: storedURL.absoluteString, localRelativePath: nil,
            mimeType: mimeType)
        return AudioFileLibrary(
            id: UUID(), name: "رابط صوت مباشر", origin: .link,
            importedAt: Date(), voices: [voice])
    }

    /// بصمات بيانات صوتية معروفة في أول البث، لتمييزه من قائمة نصية
    /// حتى إن أعلن الخادم نوع محتوى عاماً.
    static func looksLikeAudioData(_ data: Data) -> Bool {
        guard data.count >= 4 else { return false }
        let head = [UInt8](data.prefix(12))
        if head.starts(with: [0x49, 0x44, 0x33]) { return true } // ID3 / MP3
        if head.starts(with: [0x4F, 0x67, 0x67, 0x53]) { return true } // OggS
        if head.starts(with: [0x66, 0x4C, 0x61, 0x43]) { return true } // fLaC
        if head.starts(with: [0x52, 0x49, 0x46, 0x46]) { return true } // RIFF/WAV
        if head.count >= 8,
           Array(head[4..<8]) == [0x66, 0x74, 0x79, 0x70] { return true } // ftyp
        // إطار ADTS/AAC أو MP3 بلا وسم: بتات مزامنة 0xFFF.
        if head[0] == 0xFF, head[1] & 0xF0 == 0xF0 { return true }
        return false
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
    /// مجموع الأصوات المحفوظة في كل المكتبات، لعدّاد «صوتياتي المحفوظة».
    var savedAudioVoicesCount: Int {
        audioLibraries.reduce(0) { $0 + $1.voices.count }
    }

    func importAudioFile(from url: URL) {
        guard !isImportingAudioFile else { return }
        let ext = url.pathExtension.lowercased()
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        ProblemLog.shared.log("استيراد ملف صوتيات",
                              "بدء قراءة ملف بامتداد \(ext.isEmpty ? "بلا امتداد" : ext) وحجم \(size) بايت")
        isImportingAudioFile = true
        audioFileMessage = nil
        // وصول آمن يُمسك من لحظة الاختيار حتى ينتهي النسخ والقراءة،
        // حتى لا تنتهي صلاحية رابط الملف قبل العمل الخلفي.
        let scoped = url.startAccessingSecurityScopedResource()
        Task {
            defer {
                if scoped { url.stopAccessingSecurityScopedResource() }
                isImportingAudioFile = false
            }
            do {
                let library = try await Task.detached(priority: .userInitiated) {
                    try AudioLibraryImporter.importFile(from: url)
                }.value
                addAudioLibrary(library)
            } catch let error as AudioLibraryError {
                ProblemLog.shared.log("استيراد ملف صوتيات", "فشل: \(error.text)")
                audioFileMessage = error.text
            } catch {
                ProblemLog.shared.log("استيراد ملف صوتيات",
                                      "فشل غير متوقع: \(ProblemLog.errorCode(error))")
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
            ProblemLog.shared.log("استيراد رابط صوتيات", "رابط غير صالح الصيغة")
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
                ProblemLog.shared.log("استيراد رابط صوتيات", "فشل: \(error.text)")
                audioFileMessage = error.text
            } catch {
                ProblemLog.shared.log("استيراد رابط صوتيات",
                                      "فشل غير متوقع: \(ProblemLog.errorCode(error))")
                audioFileMessage = "تعذّر استيراد ملف الصوتيات من الرابط. حاول مرة أخرى."
            }
        }
    }

    /// لصق محتوى ملف صوتيات نصاً: بديل احتياطي إن تعذر منتقي
    /// الملفات. المحتوى لا يُسجل في سجل المشاكل أبداً، فقط عدد
    /// حروفه والأصوات المستخرجة.
    func importAudioPlaylistText(_ text: String, name: String = "") {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            audioFileMessage = "الصق محتوى ملف الصوتيات أولاً، أو اضغط «لصق من الحافظة»."
            return
        }
        guard !isImportingAudioFile else { return }
        isImportingAudioFile = true
        audioFileMessage = nil
        ProblemLog.shared.log("لصق محتوى صوتيات",
                              "بدء تحليل محتوى ملصوق من \(trimmed.count) حرفاً")
        Task {
            defer { isImportingAudioFile = false }
            do {
                let library = try await Task.detached(priority: .userInitiated) {
                    try AudioLibraryImporter.importPastedText(trimmed, name: name)
                }.value
                addAudioLibrary(library)
            } catch let error as AudioLibraryError {
                ProblemLog.shared.log("لصق محتوى صوتيات", "فشل: \(error.text)")
                audioFileMessage = error.text
            } catch {
                ProblemLog.shared.log("لصق محتوى صوتيات",
                                      "فشل غير متوقع: \(ProblemLog.errorCode(error))")
                audioFileMessage = "تعذّر قراءة المحتوى الملصوق. الصق محتوى ملف M3U كاملاً وحاول مرة أخرى."
            }
        }
    }

    /// حفظ كل صوتيات المكتبات المستوردة محلياً دفعة واحدة وتأكيد
    /// عددها، كما في زر «حفظ كل صوتيات ملف». الاستيراد نفسه يحفظ
    /// تلقائياً، وهذا الزر يعيد الحفظ ويطمئن المستخدم بالعدّاد.
    func saveAllAudioLibraries() {
        guard !audioLibraries.isEmpty else {
            audioFileMessage = "لا صوتيات لحفظها بعد. استورد ملف M3U أولاً فيُحفظ كل ما فيه تلقائياً."
            return
        }
        AudioLibraryStore.save(audioLibraries)
        ProblemLog.shared.log("حفظ الصوتيات",
                              "حُفظت \(audioLibraries.count) مكتبة فيها \(savedAudioVoicesCount) صوتاً")
        audioFileMessage = "حُفظت كل صوتياتك المحفوظة: \(savedAudioVoicesCount) صوتاً في \(audioLibraries.count) مكتبة، محلياً على هذا الجهاز."
    }

    private func addAudioLibrary(_ library: AudioFileLibrary) {
        // استيراد الملف نفسه من جديد يستبدل نسخته القديمة بالاسم نفسه.
        let replaced = audioLibraries.filter {
            $0.name == library.name && $0.origin == library.origin
        }
        for old in replaced {
            AudioLibraryStore.deleteFiles(for: old.id)
            if old.id != library.id {
                recordCloudTombstone("library:\(old.id.uuidString)")
            }
        }
        clearCloudTombstone("library:\(library.id.uuidString)")
        audioLibraries.removeAll {
            $0.name == library.name && $0.origin == library.origin
        }
        audioLibraries.insert(library, at: 0)
        AudioLibraryStore.save(audioLibraries)
        cloudSyncLocalChanged()
        ProblemLog.shared.log(
            "استيراد صوتيات",
            "نجح استيراد مكتبة من نوع \(library.origin.title): \(library.voices.count) صوتاً، والمجموع المحفوظ \(savedAudioVoicesCount) صوتاً")
        audioFileMessage = "تم حفظ كل صوتيات «\(library.name)» تلقائياً: \(library.voices.count) صوتاً في صوتياتي المحفوظة. اختر صوتاً لتشغيله تعليقاً."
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
        cloudSyncLocalChanged()
    }

    /// حذف مكتبة صوتيات محفوظة وملفاتها المنسوخة من الجهاز.
    func deleteAudioLibrary(_ library: AudioFileLibrary) {
        recordCloudTombstone("library:\(library.id.uuidString)")
        audioLibraries.removeAll { $0.id == library.id }
        AudioLibraryStore.deleteFiles(for: library.id)
        AudioLibraryStore.save(audioLibraries)
        cloudSyncLocalChanged()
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
            ProblemLog.shared.log("تبديل الصوت", "صوت مستورد بلا رابط تشغيل صالح")
            audioFileMessage = "هذا الصوت بلا رابط تشغيل صالح في ملفه."
            return false
        }
        ProblemLog.shared.log("تبديل الصوت",
                              "اختيار صوت رقم \(voice.number) من مكتبة محفوظة، مضيف \(ProblemLog.hostOnly(url))")
        let wasPlaying = isPlaying
        // توكن المستخدم يُطبَّق على رابط الصوت المستخرج وقت التشغيل:
        // يُضاف أو تُستبدل قيمته القديمة، ولا يمس روابط الاشتراكات
        // أو الصورة، ولا يدخل آخر الروابط.
        let playURL = AudioTokenApplier.apply(
            to: url, token: AudioTokenStore.load(),
            parameter: audioTokenParameterName)
        let loaded = load(kind: .audio, urlString: playURL.absoluteString,
                          name: voice.name, rememberLink: false, ref: nil,
                          sourceLabel: "ملف صوتيات «\(library.name)»",
                          preferExactURL: true,
                          mimeType: voice.mimeType) { [weak self] in
            guard wasPlaying else { return }
            self?.reapplyOffsetAfterAudioSwitch()
        }
        if loaded {
            audioFileMessage = nil
        }
        return loaded
    }
}
