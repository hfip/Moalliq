import Foundation
import Security

/// حفظ كلمات مرور الاشتراكات في Keychain فقط، بمفتاح لكل مصدر.
/// كل العمليات آمنة عند الفشل: لا انهيار ولا قيم افتراضية خطرة.
enum KeychainStore {
    private static let service = "com.moalliq.app.sources"

    static func save(password: String, sourceId: UUID) {
        let account = sourceId.uuidString
        delete(sourceId: sourceId)
        guard !password.isEmpty, let data = password.data(using: .utf8) else { return }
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

    static func load(sourceId: UUID) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: sourceId.uuidString,
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let password = String(data: data, encoding: .utf8) else {
            return nil
        }
        return password
    }

    static func delete(sourceId: UUID) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: sourceId.uuidString,
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny
        ]
        SecItemDelete(query as CFDictionary)
    }
}

/// أخطاء اشتراك/مصدر برسائل عربية جاهزة للعرض.
enum SourceError: Error {
    case message(String)
    var text: String {
        switch self {
        case .message(let value): return value
        }
    }
}

@MainActor
extension MatchEngine {

    // MARK: - إدارة المصادر المحفوظة

    /// إضافة مصدر جديد وحفظه ثم تحميل قنواته فوراً.
    @discardableResult
    func addSource(name: String, kind: SourceKind, host: String,
                   username: String, password: String, playlistURL: String) -> Bool {
        var source: IPTVSource
        switch kind {
        case .xtream:
            let normalizedHost = Self.normalizeHost(host)
            let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let normalizedHost, !user.isEmpty, !password.isEmpty else {
                sourceMessage = "أكمل بيانات الاشتراك: الخادم واسم المستخدم وكلمة المرور."
                return false
            }
            let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
            source = IPTVSource(
                name: label.isEmpty ? (URL(string: normalizedHost)?.host ?? "اشتراك IPTV") : label,
                kind: .xtream, host: normalizedHost, username: user
            )
            KeychainStore.save(password: password, sourceId: source.id)
        case .m3u:
            let url = playlistURL.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let parsed = URL(string: url),
                  let scheme = parsed.scheme?.lowercased(),
                  scheme == "http" || scheme == "https" else {
                sourceMessage = "رابط قائمة M3U غير صالح. الصق رابطاً يبدأ بـ http أو https."
                return false
            }
            let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
            source = IPTVSource(
                name: label.isEmpty ? (parsed.host ?? "قائمة M3U") : label,
                kind: .m3u, playlistURL: url
            )
        }
        clearCloudTombstone("source:\(source.id.uuidString)")
        var updated = sources
        updated.append(source)
        setSources(updated)
        persistSources()
        // أدوار صريحة: أول مصدر للصورة، وثاني مصدر مختلف يُعيَّن
        // تلقائياً مصدراً للصوت حتى يعمل حل الاشتراكين فوراً.
        if defaultVideoSourceId == nil {
            setDefaultSource(source.id, kind: .video)
        }
        if sources.count >= 2,
           defaultAudioSourceId == nil || defaultAudioSourceId == defaultVideoSourceId,
           source.id != defaultVideoSourceId {
            setDefaultSource(source.id, kind: .audio)
            sourceMessage = "عيّنت «\(source.name)» مصدر الصوت الافتراضي: الصورة من اشتراك والصوت من اشتراك ثانٍ، اتصال واحد في كل اشتراك."
        } else {
            sourceMessage = nil
        }
        ProblemLog.shared.log("مصادر",
                              "أُضيف مصدر من نوع \(source.kind.title)، مضيف \(ProblemLog.hostOnly(source.host ?? source.playlistURL ?? ""))")
        loadChannels(for: source)
        return true
    }

    func deleteSource(_ source: IPTVSource) {
        recordCloudTombstone("source:\(source.id.uuidString)")
        if selectedVideoRef?.sourceId == source.id { closeStream(kind: .video) }
        if selectedAudioRef?.sourceId == source.id { closeStream(kind: .audio) }
        setSources(sources.filter { $0.id != source.id })
        if defaultVideoSourceId == source.id { setDefaultSource(nil, kind: .video) }
        if defaultAudioSourceId == source.id { setDefaultSource(nil, kind: .audio) }
        persistSources()
        KeychainStore.delete(sourceId: source.id)
        setChannels([], for: source.id)
        setCategories([], for: source.id)
        setAccountSummary(nil, for: source.id)
        setFavoriteChannels(favoriteChannels.filter { $0.sourceId != source.id })
        setRecentChannels(recentChannels.filter { $0.sourceId != source.id })
        persistFavorites()
        persistRecentChannels()
    }

    private func persistSources() {
        if let data = try? JSONEncoder().encode(sources) {
            userDefaults.set(data, forKey: sourcesDefaultsKey)
        }
        cloudSyncLocalChanged()
    }

    private func persistFavorites() {
        if let data = try? JSONEncoder().encode(favoriteChannels) {
            userDefaults.set(data, forKey: favoritesDefaultsKey)
        }
        cloudSyncLocalChanged()
    }

    private func persistRecentChannels() {
        if let data = try? JSONEncoder().encode(recentChannels) {
            userDefaults.set(data, forKey: recentChannelsDefaultsKey)
        }
        cloudSyncLocalChanged()
    }

    func channelCount(for source: IPTVSource) -> Int? {
        channelsBySource[source.id]?.count
    }

    // MARK: - تحميل قنوات مصدر

    func loadChannels(for source: IPTVSource) {
        guard loadingSourceId == nil else { return }
        setLoadingSourceId(source.id)
        sourceMessage = nil
        Task {
            defer { setLoadingSourceId(nil) }
            do {
                switch source.kind {
                case .xtream:
                    try await loadXtreamChannels(source: source)
                case .m3u:
                    try await loadM3UChannels(source: source)
                }
                let count = channelsBySource[source.id]?.count ?? 0
                ProblemLog.shared.log("مصادر",
                                      "حُمّلت قنوات مصدر من نوع \(source.kind.title): \(count) قناة")
                sourceMessage = "«\(source.name)»: تم تحميل \(count) قناة."
            } catch let error as SourceError {
                ProblemLog.shared.log("مصادر", "فشل تحميل قنوات مصدر: \(error.text)")
                sourceMessage = error.text
            } catch {
                ProblemLog.shared.log("مصادر",
                                      "فشل تحميل قنوات مصدر: \(ProblemLog.errorCode(error))")
                sourceMessage = "تعذّر تحميل قنوات «\(source.name)». تأكد من الاتصال والبيانات ثم حاول مرة أخرى."
            }
        }
    }

    /// تحميل قنوات مصدر وانتظار انتهائه (لحلّ مرجع قناة محفوظة).
    func ensureChannelsLoaded(for source: IPTVSource) async {
        if channelsBySource[source.id] != nil { return }
        setLoadingSourceId(source.id)
        defer { setLoadingSourceId(nil) }
        do {
            switch source.kind {
            case .xtream: try await loadXtreamChannels(source: source)
            case .m3u: try await loadM3UChannels(source: source)
            }
        } catch let error as SourceError {
            sourceMessage = error.text
        } catch {
            sourceMessage = "تعذّر تحميل قنوات «\(source.name)»."
        }
    }

    private func loadM3UChannels(source: IPTVSource) async throws {
        guard let urlString = source.playlistURL, let url = URL(string: urlString) else {
            throw SourceError.message("رابط قائمة «\(source.name)» غير صالح.")
        }
        let data = try await Self.fetchData(url: url, timeout: 20, maxBytes: 8_000_000,
                                            tooLargeMessage: "القائمة أكبر من الحد المسموح (8 ميغابايت).")
        guard let text = String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .isoLatin1) else {
            throw SourceError.message("تعذّرت قراءة قائمة «\(source.name)». تأكد أنها ملف M3U نصي.")
        }
        let parsed = Self.parsePlaylist(text, baseURL: url)
        guard !parsed.isEmpty else {
            throw SourceError.message("لم أجد قنوات في قائمة «\(source.name)».")
        }
        let channels = parsed.enumerated().map { index, channel in
            SourceChannel(sourceId: source.id, key: "m3u-\(index)-\(channel.name)",
                          name: channel.name, group: channel.group,
                          streamId: nil, directURL: channel.url)
        }
        setChannels(channels, for: source.id)
    }

    private func loadXtreamChannels(source: IPTVSource) async throws {
        guard let host = source.host, let username = source.username,
              let password = KeychainStore.load(sourceId: source.id) else {
            throw SourceError.message("بيانات اشتراك «\(source.name)» ناقصة. احذفه وأضفه من جديد.")
        }

        // 1) التحقق من الحساب وحالته
        let account = try await Self.xtreamJSON(host: host, username: username,
                                                password: password, action: nil)
        guard let root = account as? [String: Any],
              let userInfo = root["user_info"] as? [String: Any] else {
            throw SourceError.message("رد خادم «\(source.name)» غير مفهوم. تأكد من رابط الخادم.")
        }
        let auth = Self.flexInt(userInfo["auth"]) ?? 0
        guard auth == 1 else {
            throw SourceError.message("بيانات اشتراك «\(source.name)» غير صحيحة. تأكد من اسم المستخدم وكلمة المرور.")
        }
        let status = (userInfo["status"] as? String) ?? ""
        if status.lowercased() != "active", !status.isEmpty {
            throw SourceError.message("حساب «\(source.name)» حالته: \(status). قد يكون منتهياً أو موقوفاً؛ راجع مزوّدك.")
        }
        setSourceMaxConnections(Self.flexInt(userInfo["max_connections"]), for: source.id)
        setAccountSummary(Self.accountSummary(userInfo: userInfo), for: source.id)

        // 2) التصنيفات
        if let categoriesJSON = try? await Self.xtreamJSON(host: host, username: username,
                                                           password: password,
                                                           action: "get_live_categories"),
           let list = categoriesJSON as? [[String: Any]] {
            let categories = list.compactMap { item -> XtreamCategory? in
                guard let id = Self.flexString(item["category_id"]),
                      let name = item["category_name"] as? String, !name.isEmpty else { return nil }
                return XtreamCategory(id: id, name: name)
            }
            setCategories(categories, for: source.id)
        }

        // 3) القنوات المباشرة
        let streamsJSON = try await Self.xtreamJSON(host: host, username: username,
                                                    password: password,
                                                    action: "get_live_streams")
        guard let list = streamsJSON as? [[String: Any]] else {
            throw SourceError.message("تعذّرت قراءة قنوات «\(source.name)» من الخادم.")
        }
        let categoryNames = Dictionary(
            (categoriesBySource[source.id] ?? []).map { ($0.id, $0.name) },
            uniquingKeysWith: { first, _ in first }
        )
        var channels: [SourceChannel] = []
        channels.reserveCapacity(min(list.count, 20000))
        for item in list.prefix(20000) {
            guard let streamId = Self.flexInt(item["stream_id"]) else { continue }
            let name = (item["name"] as? String)?.trimmingCharacters(in: .whitespaces)
            let categoryId = Self.flexString(item["category_id"])
            channels.append(SourceChannel(
                sourceId: source.id,
                key: "xtream-\(streamId)",
                name: (name?.isEmpty == false) ? name! : "قناة \(streamId)",
                group: categoryId.flatMap { categoryNames[$0] },
                streamId: streamId,
                directURL: nil,
                channelNumber: Self.flexInt(item["num"]),
                epgChannelId: Self.flexString(item["epg_channel_id"])
            ))
        }
        guard !channels.isEmpty else {
            throw SourceError.message("اشتراك «\(source.name)» لا يحتوي قنوات مباشرة.")
        }
        setChannels(channels, for: source.id)
    }

    private static func accountSummary(userInfo: [String: Any]) -> String {
        var parts: [String] = ["الحساب مفعّل"]
        if let expRaw = flexString(userInfo["exp_date"]),
           let exp = TimeInterval(expRaw), exp > 0 {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.locale = Locale(identifier: "ar")
            parts.append("ينتهي في \(formatter.string(from: Date(timeIntervalSince1970: exp)))")
        }
        if let maxConnections = flexInt(userInfo["max_connections"]) {
            parts.append("الحد الأقصى للاتصالات: \(maxConnections)")
            if maxConnections == 1 {
                parts.append("اتصال واحد فقط: فعّل وضع الاتصال الواحد واختر الصوت من داخل القناة أو من مصدر آخر")
            }
        }
        if let active = flexInt(userInfo["active_cons"]) {
            parts.append("اتصالات نشطة الآن: \(active)")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: - شبكة Xtream

    /// تطبيع رابط الخادم: إضافة http:// إن غابت وإزالة الشرطة الأخيرة.
    static func normalizeHost(_ raw: String) -> String? {
        var host = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty else { return nil }
        if !host.lowercased().hasPrefix("http://"), !host.lowercased().hasPrefix("https://") {
            host = "http://" + host
        }
        while host.hasSuffix("/") { host.removeLast() }
        guard let url = URL(string: host), url.host != nil else { return nil }
        return host
    }

    private static func xtreamJSON(host: String, username: String,
                                   password: String, action: String?) async throws -> Any {
        guard var components = URLComponents(string: host + "/player_api.php") else {
            throw SourceError.message("رابط الخادم غير صالح.")
        }
        var query = [
            URLQueryItem(name: "username", value: username),
            URLQueryItem(name: "password", value: password)
        ]
        if let action {
            query.append(URLQueryItem(name: "action", value: action))
        }
        components.queryItems = query
        guard let url = components.url else {
            throw SourceError.message("تعذّر بناء رابط الاتصال بالخادم.")
        }
        let data: Data
        do {
            data = try await fetchData(url: url, timeout: 30, maxBytes: 80_000_000,
                                       tooLargeMessage: "رد الخادم أكبر من الحد المسموح.")
        } catch let error as SourceError {
            throw error
        } catch {
            throw SourceError.message("الخادم لا يرد. تأكد من رابط الخادم واتصالك ثم حاول مرة أخرى.")
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) else {
            throw SourceError.message("رد الخادم غير مفهوم. تأكد أن الرابط لخادم Xtream صحيح.")
        }
        return json
    }

    static func fetchData(url: URL, timeout: TimeInterval, maxBytes: Int,
                          tooLargeMessage: String) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        request.setValue("Moalliq/3.3.1", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse {
            if http.statusCode == 401 || http.statusCode == 403 {
                throw SourceError.message("الخادم رفض البيانات (غير مصرّح). تأكد من اسم المستخدم وكلمة المرور.")
            }
            guard (200...299).contains(http.statusCode) else {
                throw SourceError.message("تعذّر الاتصال بالخادم (رد \(http.statusCode)).")
            }
        }
        guard data.count <= maxBytes else {
            throw SourceError.message(tooLargeMessage)
        }
        return data
    }

    /// بناء رابط قناة اشتراك. يُستخدم للتشغيل فقط ولا يُعرض ولا يُحفظ.
    func streamURL(source: IPTVSource, channel: SourceChannel) -> String? {
        if let direct = channel.directURL { return direct }
        guard let host = source.host, let username = source.username,
              let streamId = channel.streamId,
              let password = KeychainStore.load(sourceId: source.id) else {
            return nil
        }
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/")
        let user = username.addingPercentEncoding(withAllowedCharacters: allowed) ?? username
        let pass = password.addingPercentEncoding(withAllowedCharacters: allowed) ?? password
        return "\(host)/live/\(user)/\(pass)/\(streamId).m3u8"
    }

    // MARK: - اختيار قناة للصورة أو الصوت

    func isSelected(_ channel: SourceChannel, kind: StreamKind) -> Bool {
        let ref = kind == .video ? selectedVideoRef : selectedAudioRef
        return ref?.sourceId == channel.sourceId && ref?.channelKey == channel.key
    }

    func selectChannel(_ channel: SourceChannel, as kind: StreamKind,
                       afterLoad: (() -> Void)? = nil) {
        guard let source = sources.first(where: { $0.id == channel.sourceId }) else { return }
        guard let url = streamURL(source: source, channel: channel) else {
            sourceMessage = "تعذّر بناء رابط قناة «\(channel.name)». تأكد من بيانات مصدرها."
            return
        }
        let ref = ChannelRef(sourceId: channel.sourceId, channelKey: channel.key,
                             channelName: channel.name, directURL: nil)
        // لا يُحفظ الرابط في آخر الروابط لأنه قد يحتوي كلمة المرور.
        ProblemLog.shared.log("تبديل الصوت",
                              "اختيار قناة \(kind == .video ? "صورة" : "صوت") من مصدر \(source.kind.title)، مضيف \(ProblemLog.hostOnly(url))")
        if load(kind: kind, urlString: url, name: channel.name,
                rememberLink: false, ref: ref,
                autoplay: kind == .video, afterLoad: afterLoad) {
            rememberRecentChannel(channel)
            sourceMessage = kind == .video
                ? "قناة الصورة: \(channel.name) (من \(source.name))"
                : "قناة الصوت: \(channel.name) (من \(source.name))"
        }
    }

    /// حلّ مرجع قناة محفوظة وتحميله؛ عند غيابه يُستخدم الرابط المباشر الاحتياطي.
    func loadRef(_ ref: ChannelRef?, fallbackURL: String, kind: StreamKind) async -> Bool {
        if let ref, let sourceId = ref.sourceId, let channelKey = ref.channelKey {
            guard let source = sources.first(where: { $0.id == sourceId }) else {
                statusMessage = "مصدر قناة «\(ref.channelName ?? "")» المحفوظة لم يعد موجوداً. أضف المصدر من جديد."
                return false
            }
            await ensureChannelsLoaded(for: source)
            guard let channel = channelsBySource[sourceId]?.first(where: { $0.key == channelKey })
                    ?? channelsBySource[sourceId]?.first(where: { $0.name == ref.channelName }) else {
                statusMessage = "لم أجد قناة «\(ref.channelName ?? "")» في مصدر «\(source.name)» الآن."
                return false
            }
            guard let url = streamURL(source: source, channel: channel) else {
                statusMessage = "تعذّر بناء رابط قناة «\(channel.name)»."
                return false
            }
            return load(kind: kind, urlString: url, name: channel.name,
                        rememberLink: false, ref: ref)
        }
        let fallback = fallbackURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !fallback.isEmpty else {
            statusMessage = "لا مصدر محفوظاً لهذا الطرف في القناة المدمجة."
            return false
        }
        return load(kind: kind, urlString: fallback)
    }

    // MARK: - المفضلة والمؤخراً

    func isFavorite(_ channel: SourceChannel) -> Bool {
        favoriteChannelIds.contains(channel.id)
    }

    func toggleFavorite(_ channel: SourceChannel) {
        if isFavorite(channel) {
            recordCloudTombstone(
                "favorite:\(channel.sourceId.uuidString)|\(channel.key)")
            setFavoriteChannels(favoriteChannels.filter {
                !($0.sourceId == channel.sourceId && $0.channelKey == channel.key)
            })
        } else {
            clearCloudTombstone(
                "favorite:\(channel.sourceId.uuidString)|\(channel.key)")
            var updated = favoriteChannels
            updated.insert(SavedChannel(sourceId: channel.sourceId, channelKey: channel.key,
                                        name: channel.name, group: channel.group), at: 0)
            setFavoriteChannels(updated)
        }
        persistFavorites()
    }

    private func rememberRecentChannel(_ channel: SourceChannel) {
        clearCloudTombstone(
            "recent:\(channel.sourceId.uuidString)|\(channel.key)")
        var updated = recentChannels.filter {
            !($0.sourceId == channel.sourceId && $0.channelKey == channel.key)
        }
        updated.insert(SavedChannel(sourceId: channel.sourceId, channelKey: channel.key,
                                    name: channel.name, group: channel.group), at: 0)
        setRecentChannels(Array(updated.prefix(20)))
        persistRecentChannels()
    }

    /// اختيار قناة من المفضلة/المؤخراً بعد التأكد من تحميل مصدرها.
    func selectSavedChannel(_ saved: SavedChannel, as kind: StreamKind) {
        guard let source = sources.first(where: { $0.id == saved.sourceId }) else {
            sourceMessage = "مصدر قناة «\(saved.name)» لم يعد موجوداً."
            return
        }
        Task {
            await ensureChannelsLoaded(for: source)
            guard let channel = channelsBySource[source.id]?.first(where: { $0.key == saved.channelKey })
                    ?? channelsBySource[source.id]?.first(where: { $0.name == saved.name }) else {
                sourceMessage = "لم أجد قناة «\(saved.name)» في مصدر «\(source.name)» الآن."
                return
            }
            selectChannel(channel, as: kind)
        }
    }

    // MARK: - المزامنة التلقائية بوسوم التوقيت

    /// حساب فرق التوقيت بين البثين من EXT-X-PROGRAM-DATE-TIME وتطبيقه.
    func autoSync() {
        if useInternalAudio {
            autoSyncMessage = "الصوت من داخل قناة الفيديو نفسه، فالمزامنة كاملة أصلاً ولا حاجة لمزامنة تلقائية أو يدوية."
            return
        }
        guard hasVideo, hasAudio, let videoURL = currentVideoURL,
              let audioURL = currentAudioURL else {
            autoSyncMessage = "اختر قناة الصورة وقناة الصوت أولاً ثم اضغط «مزامنة تلقائية»."
            return
        }
        guard !isAutoSyncing else { return }
        setIsAutoSyncing(true)
        autoSyncMessage = "جارٍ قراءة توقيت البثين…"
        Task {
            defer { setIsAutoSyncing(false) }
            async let videoEdge = Self.fetchLiveEdge(url: videoURL)
            async let audioEdge = Self.fetchLiveEdge(url: audioURL)
            let videoDate = await videoEdge
            let audioDate = await audioEdge
            guard let videoDate, let audioDate else {
                ProblemLog.shared.log("مزامنة", "مزامنة تلقائية تعذّرت: لا وسم توقيت في أحد البثين")
                autoSyncMessage = "أحد المصدرين لا يبث وسم توقيت (EXT-X-PROGRAM-DATE-TIME)، فلا يمكن حساب المزامنة تلقائياً. استخدم الضبط اليدوي بالأسفل."
                return
            }
            // موجب = تأخير الصوت: إن كان محتوى الصوت أحدث من الصورة أخّرناه.
            let desired = audioDate.timeIntervalSince(videoDate)
            let clamped = min(max(desired.rounded(), -120), 120)
            setTargetOffsetValue(clamped)
            setOffsetSource(.automatic)
            ProblemLog.shared.log("مزامنة", "مزامنة تلقائية نجحت، إزاحة \(safeRoundedInt(clamped, limit: 120)) ثانية")
            let vlcNote = (videoEngineKind == .vlc || audioEngineKind == .vlc)
                ? " مع محرك VLC النتيجة تقريبية لأن تأخير بدئه يختلف عن مشغّل آبل؛ الضبط اليدوي هو المرجع."
                : ""
            autoSyncMessage = "تمت المزامنة التلقائية: إزاحة \(safeRoundedInt(clamped, limit: 120)) ثانية بناء على توقيت البثين. اضبط يدوياً إن لزم.\(vlcNote)"
            resyncApplyingDelays()
        }
    }

    func startAutoRecheck() {
        stopAutoRecheck()
        autoRecheckTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                guard let self, !Task.isCancelled else { return }
                await self.recheckDrift()
            }
        }
    }

    func stopAutoRecheck() {
        autoRecheckTask?.cancel()
        autoRecheckTask = nil
    }

    /// إعادة فحص الانحراف وتصحيحه إن تجاوز ثانيتين.
    private func recheckDrift() async {
        guard autoRecheckEnabled, isPlaying, !useInternalAudio, hasVideo, hasAudio,
              let videoURL = currentVideoURL, let audioURL = currentAudioURL else {
            return
        }
        async let videoEdge = Self.fetchLiveEdge(url: videoURL)
        async let audioEdge = Self.fetchLiveEdge(url: audioURL)
        guard let videoDate = await videoEdge, let audioDate = await audioEdge else {
            return
        }
        let desired = min(max(audioDate.timeIntervalSince(videoDate).rounded(), -120), 120)
        if abs(desired - targetOffset) > 2 {
            setOffset(desired, source: .automatic)
            autoSyncMessage = "صحّحت إعادة الفحص التلقائية الانحراف إلى إزاحة \(Int(desired)) ثانية."
        }
    }

    /// جلب زمن الحافة الحية لبث HLS من وسوم التوقيت، مع تتبّع أول variant.
    static func fetchLiveEdge(url: URL) async -> Date? {
        var current = url
        for _ in 0..<3 {
            guard let data = try? await fetchData(url: current, timeout: 15,
                                                  maxBytes: 2_000_000,
                                                  tooLargeMessage: ""),
                  let text = String(data: data, encoding: .utf8) else {
                return nil
            }
            if let edge = liveEdgeDate(fromPlaylist: text) {
                return edge
            }
            guard let variant = firstVariantURL(in: text, baseURL: current) else {
                return nil
            }
            current = variant
        }
        return nil
    }

    /// آخر وسم برنامج زمني + مدد المقاطع التي تليه = زمن الحافة الحية.
    static func liveEdgeDate(fromPlaylist text: String) -> Date? {
        var lastProgramDate: Date?
        var durationAfter: Double = 0
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#EXT-X-PROGRAM-DATE-TIME:") {
                let value = String(line.dropFirst("#EXT-X-PROGRAM-DATE-TIME:".count))
                    .trimmingCharacters(in: .whitespaces)
                if let date = parseProgramDate(value) {
                    lastProgramDate = date
                    durationAfter = 0
                }
            } else if line.hasPrefix("#EXTINF:") {
                let value = line.dropFirst("#EXTINF:".count)
                    .split(separator: ",").first.map(String.init) ?? ""
                if lastProgramDate != nil, let duration = Double(value) {
                    durationAfter += duration
                }
            }
        }
        guard let lastProgramDate else { return nil }
        return lastProgramDate.addingTimeInterval(durationAfter)
    }

    private static func firstVariantURL(in text: String, baseURL: URL) -> URL? {
        var sawStreamInf = false
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#EXT-X-STREAM-INF") {
                sawStreamInf = true
                continue
            }
            if sawStreamInf, !line.isEmpty, !line.hasPrefix("#") {
                return URL(string: line, relativeTo: baseURL)?.absoluteURL
            }
        }
        return nil
    }

    private static func parseProgramDate(_ value: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: value) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: value)
    }

    // MARK: - فك مرن لحقول Xtream متغيرة الأنواع

    static func flexInt(_ value: Any?) -> Int? {
        switch value {
        case let number as NSNumber:
            return number.intValue
        case let string as String:
            return Int(string.trimmingCharacters(in: .whitespaces))
        default:
            return nil
        }
    }

    static func flexString(_ value: Any?) -> String? {
        switch value {
        case let string as String:
            let trimmed = string.trimmingCharacters(in: .whitespaces)
            return trimmed.isEmpty ? nil : trimmed
        case let number as NSNumber:
            return number.stringValue
        default:
            return nil
        }
    }
}
