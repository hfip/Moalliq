import Foundation

/// محلّل XMLTV متدفق: يقرأ عناصر programme حدثاً حدثاً عبر XMLParser
/// ويحتفظ فقط ببرامج نافذة اليوم، بحد أقصى لعددها، حتى لا يستهلك
/// دليل ضخم ذاكرة الجهاز. لا تُحفظ أي بيانات اعتماد هنا.
final class XMLTVParser: NSObject, XMLParserDelegate {
    private(set) var programmes: [EPGProgramme] = []
    /// أسماء قنوات الدليل كما في عناصر channel، لمطابقة بديلة بالاسم.
    private(set) var channelNames: [String: String] = [:]

    private let windowStart: Date
    private let windowEnd: Date
    private let maxProgrammes = 30000

    private var currentChannelId: String?
    private var currentProgramme: (channel: String, start: Date, stop: Date)?
    private var currentElement: String?
    private var textBuffer = ""
    private var currentTitle = ""
    private var currentDescription: String?
    private var inChannel = false
    private var channelDisplayName = ""

    init(windowStart: Date, windowEnd: Date) {
        self.windowStart = windowStart
        self.windowEnd = windowEnd
    }

    func parse(data: Data) -> Bool {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.shouldProcessNamespaces = false
        return parser.parse()
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        currentElement = elementName
        textBuffer = ""
        switch elementName {
        case "channel":
            inChannel = true
            currentChannelId = attributeDict["id"]
            channelDisplayName = ""
        case "programme":
            inChannel = false
            currentTitle = ""
            currentDescription = nil
            if let channel = attributeDict["channel"],
               let startRaw = attributeDict["start"],
               let start = Self.parseXMLTVDate(startRaw) {
                let stop = attributeDict["stop"].flatMap(Self.parseXMLTVDate)
                    ?? start.addingTimeInterval(2 * 3600)
                currentProgramme = (channel, start, stop)
            } else {
                currentProgramme = nil
            }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        textBuffer += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        let text = textBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
        switch elementName {
        case "display-name" where inChannel:
            if channelDisplayName.isEmpty { channelDisplayName = text }
        case "channel":
            if let id = currentChannelId, !channelDisplayName.isEmpty {
                channelNames[id] = channelDisplayName
            }
            inChannel = false
            currentChannelId = nil
        case "title" where !inChannel:
            if currentTitle.isEmpty { currentTitle = text }
        case "desc" where !inChannel:
            if currentDescription == nil, !text.isEmpty { currentDescription = text }
        case "programme":
            if let programme = currentProgramme, !currentTitle.isEmpty,
               programme.stop > windowStart, programme.start < windowEnd,
               programmes.count < maxProgrammes {
                programmes.append(EPGProgramme(
                    epgChannelId: programme.channel,
                    title: currentTitle,
                    description: currentDescription,
                    start: programme.start,
                    stop: programme.stop
                ))
            }
            currentProgramme = nil
        default:
            break
        }
        currentElement = nil
        textBuffer = ""
    }

    /// صيغ تاريخ XMLTV الشائعة: 20261216180000 +0300 أو بدون منطقة زمنية
    /// أو بصيغة ISO. غياب المنطقة يعني توقيت الجهاز المحلي افتراضاً.
    /// منسّقات تاريخ تُبنى مرة واحدة: بناء DateFormatter لكل برنامج
    /// في دليل بعشرات آلاف البرامج كان مكلفاً جداً.
    private static let dateFormatters: [DateFormatter] = [
        "yyyyMMddHHmmss Z", "yyyyMMddHHmmssZ", "yyyyMMddHHmm Z",
        "yyyyMMddHHmmss", "yyyyMMddHHmm"
    ].map { format in
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        if !format.contains("Z") {
            formatter.timeZone = TimeZone.current
        }
        return formatter
    }

    private static let isoFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    static func parseXMLTVDate(_ raw: String) -> Date? {
        let value = raw.trimmingCharacters(in: .whitespaces)
        for formatter in dateFormatters {
            if let date = formatter.date(from: value) { return date }
        }
        return isoFormatter.date(from: value)
    }
}

@MainActor
extension MatchEngine {

    // MARK: - تحميل مباريات اليوم من دليل الاشتراك

    /// مصادر Xtream المتاحة لدليل البرامج (قوائم M3U لا دليل لها هنا).
    var xtreamSources: [IPTVSource] {
        sources.filter { $0.kind == .xtream }
    }

    func loadMatches(source: IPTVSource) {
        guard source.kind == .xtream, !isLoadingMatches else { return }
        setIsLoadingMatches(true)
        setMatchesSourceId(source.id)
        matchesMessage = nil
        Task {
            defer { setIsLoadingMatches(false) }
            await ensureChannelsLoaded(for: source)
            guard let host = source.host, let username = source.username,
                  let password = KeychainStore.load(sourceId: source.id) else {
                matchesMessage = "بيانات اشتراك «\(source.name)» ناقصة. احذفه وأضفه من جديد."
                return
            }
            guard var components = URLComponents(string: host + "/xmltv.php") else {
                matchesMessage = "رابط خادم «\(source.name)» غير صالح."
                return
            }
            components.queryItems = [
                URLQueryItem(name: "username", value: username),
                URLQueryItem(name: "password", value: password)
            ]
            guard let url = components.url else {
                matchesMessage = "تعذّر بناء رابط دليل البرامج."
                return
            }
            // الرابط يُبنى عند الطلب فقط ولا يُحفظ ولا يُعرض، لأنه يحمل كلمة المرور.
            let calendar = Calendar.current
            let dayStart = calendar.startOfDay(for: Date())
            let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart)
                ?? dayStart.addingTimeInterval(24 * 3600)
            do {
                let data = try await Self.fetchData(
                    url: url, timeout: 60, maxBytes: 80_000_000,
                    tooLargeMessage: "دليل برامج «\(source.name)» أكبر من الحد المسموح. استخدم البحث اليدوي في القنوات."
                )
                let parser = XMLTVParser(windowStart: dayStart, windowEnd: dayEnd)
                let parsedOK = await Task.detached(priority: .userInitiated) {
                    parser.parse(data: data)
                }.value
                guard parsedOK, !parser.programmes.isEmpty else {
                    setMatches([])
                    matchesMessage = "اشتراك «\(source.name)» لا يوفّر دليل برامج لليوم، أو أن الدليل فارغ. يبقى البحث اليدوي في القنوات متاحاً بالأسفل."
                    return
                }
                // التجميع (مطابقة عناوين كل برنامج بكل مجموعة) عمل ثقيل؛
                // يُنفذ في الخلفية حتى لا يجمد الواجهة أثناء تحميل الدليل.
                let programmes = parser.programmes
                let channelNames = parser.channelNames
                let sourceChannels = channelsBySource[source.id] ?? []
                let grouped = await Task.detached(priority: .userInitiated) {
                    Self.groupMatches(programmes: programmes,
                                      channelNames: channelNames,
                                      channels: sourceChannels)
                }.value
                ProblemLog.shared.log("دليل المباريات",
                                      "حُمّل الدليل: \(grouped.count) حدثاً")
                setMatches(grouped)
                let liveCount = grouped.filter { $0.isLive() }.count
                matchesMessage = grouped.isEmpty
                    ? "الدليل موجود لكن لم تُربط برامج اليوم بقنوات الاشتراك. جرّب إظهار كل برامج اليوم أو البحث اليدوي."
                    : "تم تحميل \(grouped.count) حدثاً لليوم من دليل «\(source.name)»، منها \(liveCount) جارية الآن."
            } catch let error as SourceError {
                setMatches([])
                matchesMessage = error.text + " يبقى البحث اليدوي في القنوات متاحاً."
            } catch {
                setMatches([])
                matchesMessage = "تعذّر تحميل دليل برامج «\(source.name)». تأكد من الاتصال، ويبقى البحث اليدوي في القنوات متاحاً."
            }
        }
    }

    // MARK: - تجميع القنوات الناقلة للحدث نفسه

    /// تنظيف عنوان للمطابقة: حالة أحرف وترقيم ومسافات وكلمات بث شائعة.
    nonisolated static func normalizedTitle(_ title: String) -> String {
        var text = title.lowercased()
            .folding(options: [.diacriticInsensitive], locale: nil)
        let noise = ["live", "hd", "uhd", "4k", "fhd", "مباشر", "مباراة",
                     "مباراه", "بث", "نقل", "حصري", "replay", "إعادة", "اعاده"]
        for word in noise {
            text = text.replacingOccurrences(of: word, with: " ")
        }
        let scalars = text.unicodeScalars.map { scalar -> Character in
            CharacterSet.alphanumerics.contains(scalar) || scalar == " "
                ? Character(scalar) : " "
        }
        return String(scalars)
            .split(separator: " ")
            .joined(separator: " ")
    }

    nonisolated private static func titleTokens(_ normalized: String) -> Set<String> {
        Set(normalized.split(separator: " ").map(String.init).filter { $0.count > 1 })
    }

    nonisolated private static func titlesMatch(_ a: String, _ b: String) -> Bool {
        if a.isEmpty || b.isEmpty { return false }
        if a == b { return true }
        let tokensA = titleTokens(a)
        let tokensB = titleTokens(b)
        guard !tokensA.isEmpty, !tokensB.isEmpty else { return false }
        let shared = tokensA.intersection(tokensB).count
        let union = tokensA.union(tokensB).count
        // تشابه عالٍ فقط، حتى لا تُدمج مباريات مختلفة تتشارك اسم فريق.
        return Double(shared) / Double(union) >= 0.8
    }

    nonisolated private static let sportsNeedles = [
        " vs ", " v ", " ضد ", "league", "cup", "دوري", "كأس", "كاس",
        "football", "soccer", "sport", "رياض", "مبارا", "champions",
        "premier", "laliga", "la liga", "serie a", "bundesliga",
        "أبطال", "ابطال", "بطولة", "بطوله", "نهائي", "نصف"
    ]

    nonisolated static func groupMatches(programmes: [EPGProgramme],
                             channelNames: [String: String],
                             channels: [SourceChannel]) -> [MatchEvent] {
        // فهارس ربط الدليل بالقنوات: بالمعرّف أولاً ثم بالاسم المنظّف.
        var byEpgId: [String: SourceChannel] = [:]
        var byName: [String: SourceChannel] = [:]
        for channel in channels {
            if let epgId = channel.epgChannelId, byEpgId[epgId] == nil {
                byEpgId[epgId] = channel
            }
            let key = normalizedTitle(channel.name)
            if !key.isEmpty, byName[key] == nil {
                byName[key] = channel
            }
        }

        struct Cluster {
            var normalized: String
            var titles: [String]
            var start: Date
            var end: Date
            var entries: [MatchChannelEntry]
            var channelIds: Set<String>
        }
        var clusters: [Cluster] = []

        for programme in programmes.sorted(by: { $0.start < $1.start }) {
            let channel = byEpgId[programme.epgChannelId]
                ?? channelNames[programme.epgChannelId].flatMap { byName[normalizedTitle($0)] }
            guard let channel else { continue }
            let normalized = normalizedTitle(programme.title)
            guard !normalized.isEmpty else { continue }
            let entry = MatchChannelEntry(
                channel: channel,
                programmeTitle: programme.title,
                languageGuess: guessChannelLanguage(name: channel.name, group: channel.group)
            )
            // تجميع مع حدث قائم: عنوان مطابق/مشابه وتداخل زمني أو قرب بدء.
            var matchedIndex: Int?
            for index in clusters.indices {
                let cluster = clusters[index]
                let overlaps = programme.start < cluster.end && cluster.start < programme.stop
                let startsClose = abs(programme.start.timeIntervalSince(cluster.start)) <= 90 * 60
                if titlesMatch(cluster.normalized, normalized), overlaps || startsClose {
                    matchedIndex = index
                    break
                }
            }
            if let index = matchedIndex {
                if !clusters[index].channelIds.contains(channel.id) {
                    clusters[index].entries.append(entry)
                    clusters[index].channelIds.insert(channel.id)
                }
                clusters[index].titles.append(programme.title)
                clusters[index].start = min(clusters[index].start, programme.start)
                clusters[index].end = max(clusters[index].end, programme.stop)
            } else {
                clusters.append(Cluster(
                    normalized: normalized,
                    titles: [programme.title],
                    start: programme.start,
                    end: programme.stop,
                    entries: [entry],
                    channelIds: [channel.id]
                ))
            }
        }

        let events = clusters.map { cluster -> MatchEvent in
            // العنوان الأكثر تكراراً هو عنوان الحدث المعروض.
            let title = Dictionary(grouping: cluster.titles, by: { $0 })
                .max(by: { $0.value.count < $1.value.count })?.key
                ?? cluster.titles.first ?? ""
            let haystack = (title + " " + cluster.entries
                .map { ($0.channel.group ?? "") + " " + $0.channel.name }
                .joined(separator: " ")).lowercased()
            let sports = sportsNeedles.contains { haystack.contains($0) }
            let sortedEntries = cluster.entries.sorted { a, b in
                // العربية أولاً، ثم برقم القناة، ثم بالاسم.
                let aArabic = a.languageGuess == "عربي"
                let bArabic = b.languageGuess == "عربي"
                if aArabic != bArabic { return aArabic }
                let aNumber = a.channel.channelNumber ?? a.channel.streamId ?? Int.max
                let bNumber = b.channel.channelNumber ?? b.channel.streamId ?? Int.max
                if aNumber != bNumber { return aNumber < bNumber }
                return a.channel.name < b.channel.name
            }
            return MatchEvent(
                id: cluster.normalized + "|" + String(Int(cluster.start.timeIntervalSince1970)),
                title: title,
                start: cluster.start,
                end: cluster.end,
                entries: sortedEntries,
                isSportsLikely: sports
            )
        }
        // الجارية الآن أولاً، ثم القادمة بالأقرب، ثم المنتهية.
        let now = Date()
        return events.sorted { a, b in
            func rank(_ event: MatchEvent) -> Int {
                if event.isLive(now: now) { return 0 }
                if event.start > now { return 1 }
                return 2
            }
            if rank(a) != rank(b) { return rank(a) < rank(b) }
            if rank(a) == 0 {
                return a.entries.count > b.entries.count
            }
            return a.start < b.start
        }
    }

    /// أحداث معروضة: رياضية مرجحة فقط، أو كل برامج اليوم عند التفعيل.
    var visibleMatches: [MatchEvent] {
        showAllProgrammes ? matches : matches.filter { $0.isSportsLikely }
    }

    // MARK: - تصحيح التجميع يدوياً وفتح مباراة

    func openMatch(_ match: MatchEvent) {
        setCurrentMatch(match)
    }

    /// إضافة قناة يدوياً لمباراة أخطأ الدليل في ربطها.
    func addChannelToCurrentMatch(_ channel: SourceChannel) {
        guard var match = currentMatch,
              !match.entries.contains(where: { $0.channel.id == channel.id }) else { return }
        match.entries.append(MatchChannelEntry(
            channel: channel,
            programmeTitle: match.title,
            languageGuess: guessChannelLanguage(name: channel.name, group: channel.group),
            addedManually: true
        ))
        setCurrentMatch(match)
        updateMatchInList(match)
    }

    /// إزالة قناة أُضيفت للمباراة خطأً من التجميع التلقائي.
    func removeEntryFromCurrentMatch(_ entry: MatchChannelEntry) {
        guard var match = currentMatch else { return }
        match.entries.removeAll { $0.channel.id == entry.channel.id }
        setCurrentMatch(match)
        updateMatchInList(match)
    }

    private func updateMatchInList(_ match: MatchEvent) {
        var updated = matches
        if let index = updated.firstIndex(where: { $0.id == match.id }) {
            updated[index] = match
            setMatches(updated)
        }
    }

    // MARK: - تبديل الصوت السريع أثناء المشاهدة

    /// تبديل صوت التعليق لقناة أخرى من المباراة نفسها دون إيقاف الصورة،
    /// مع إغلاق البث الصوتي السابق وإعادة تطبيق المزامنة وتحذير الاتصال الواحد.
    func switchAudio(to channel: SourceChannel) {
        ProblemLog.shared.log("تبديل الصوت", "تبديل صوت لقناة من اشتراك آخر أو المباراة الحالية")
        let wasPlaying = isPlaying
        // الصورة لا تُمس؛ selectChannel للصوت فقط يغلق البث الصوتي
        // السابق عند بدء الجديد. إعادة المزامنة مرتبطة باكتمال
        // التحميل فتعمل أيضاً إن أجّله تحذير الاتصال الواحد ثم أكّده
        // المستخدم، ولا تحذير أصلاً إن كان الصوت من اشتراك ثانٍ.
        selectChannel(channel, as: .audio) { [weak self] in
            guard wasPlaying else { return }
            self?.reapplyOffsetAfterAudioSwitch()
        }
    }

    /// تبديل الصوت لرابط مباشر ملصوق أثناء المشاهدة دون إيقاف الصورة.
    @discardableResult
    func switchAudio(toDirectLink link: String) -> Bool {
        ProblemLog.shared.log("تبديل الصوت",
                              "تبديل صوت لرابط مباشر من مضيف \(ProblemLog.hostOnly(link))")
        let wasPlaying = isPlaying
        // رابط صوت مباشر ملصوق: جرّبه كما هو أولاً دون تعديل امتداد،
        // ولا تحفظه في آخر الروابط إن حمل توكناً في استعلامه.
        return load(kind: .audio, urlString: link,
                    rememberLink: !link.contains("token="),
                    preferExactURL: true) { [weak self] in
            guard wasPlaying else { return }
            self?.reapplyOffsetAfterAudioSwitch()
        }
    }
}
