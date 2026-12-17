import SwiftUI

/// تبديل صوت التعليق أثناء المشاهدة دون إيقاف الصورة، بخطوتين
/// كما في آيفون: أولاً اختيار مصدر الصوت (اشتراكات المستخدم،
/// مكتبات صوتيات محفوظة، مسارات داخلية، رابط مباشر)، ثم قنوات
/// الاشتراك المختار للصوت فقط أو أصوات المكتبة، ببحث بالاسم أو
/// الرقم (يقبل الأرقام العربية المشرقية ٠-٩) وفلتر رياضية وحد عرض.
/// القوائم المفلترة مخزنة خارج body وتُحدَّث عند تغيّر المدخلات فقط.
struct TVAudioSwitchView: View {
    @ObservedObject var engine: MatchEngine
    let onClose: () -> Void

    private enum Step: Equatable {
        case sources
        case channels(UUID)
        case library(UUID)
    }

    @State private var step: Step = .sources
    @State private var search = ""
    @State private var sportsOnly = true
    @State private var directLink = ""
    @State private var cachedChannels: [SourceChannel] = []
    @State private var cachedChannelsHasMore = false
    @State private var cachedVoices: [AudioVoice] = []
    @State private var cachedVoicesHasMore = false

    private let channelLimit = 60
    private let voiceLimit = 80

    var body: some View {
        TVPageView(
            title: "تبديل الصوت",
            subtitle: "الصورة تستمر؛ يُبدَّل صوت التعليق فقط ثم تُعاد المزامنة.",
            content: AnyView(content)
        )
        .onChange(of: search) { _, _ in refreshCache() }
        .onChange(of: sportsOnly) { _, _ in refreshCache() }
        .onChange(of: step) { _, _ in refreshCache() }
        .onChange(of: engine.channelsRevision) { _, _ in refreshCache() }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 28) {
            AnyView(headerBar)
            switch step {
            case .sources:
                AnyView(sourcesStep)
            case .channels(let sourceId):
                AnyView(channelsStep(sourceId: sourceId))
            case .library(let libraryId):
                AnyView(libraryStep(libraryId: libraryId))
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 16) {
            if step != .sources {
                TVChoiceButton(title: "رجوع لمصادر الصوت",
                               systemImage: "chevron.backward") {
                    step = .sources
                    search = ""
                }
            }
            Spacer()
            TVChoiceButton(title: "إغلاق", systemImage: "xmark") {
                onClose()
            }
        }
    }

    // MARK: - الخطوة الأولى: مصادر الصوت

    private var sourcesStep: some View {
        VStack(alignment: .leading, spacing: 28) {
            AnyView(TVSelectionSummaryView(engine: engine))
            AnyView(subscriptionsCard)
            AnyView(librariesCard)
            AnyView(internalTracksCard)
            AnyView(directLinkCard)
        }
    }

    private var subscriptionsCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            TVCardTitle(title: "اشتراكاتي — اختر مصدر الصوت",
                        systemImage: "person.2.fill")

            if engine.sources.isEmpty {
                Text("لا اشتراكات محفوظة بعد. أضف اشتراكك من الإعدادات أولاً.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(engine.sources) { source in
                    AnyView(sourceRow(source))
                }
            }
        }
        .tvCardStyle()
    }

    private func sourceRow(_ source: IPTVSource) -> some View {
        let isVideoSource = engine.defaultVideoSource?.id == source.id
        let count = engine.channelCount(for: source)
        return HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    Text(source.name)
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if isVideoSource {
                        Text("اشتراك الصورة")
                            .font(.headline.bold())
                            .foregroundStyle(MoalliqTheme.orange)
                    }
                }
                Text(tvasSourceDetail(source: source, count: count,
                                      isVideoSource: isVideoSource))
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            TVChoiceButton(title: "قنوات الصوت",
                           systemImage: "speaker.wave.2.fill") {
                if engine.channelsBySource[source.id] == nil {
                    engine.loadChannels(for: source)
                }
                search = ""
                sportsOnly = true
                step = .channels(source.id)
            }
        }
        .padding(18)
        .background(Color.white.opacity(0.05),
                    in: RoundedRectangle(cornerRadius: 16))
    }

    private func tvasSourceDetail(source: IPTVSource, count: Int?,
                                  isVideoSource: Bool) -> String {
        var parts: [String] = []
        if let role = engine.sourceRoleText(source) {
            parts.append(role)
        }
        if let count {
            parts.append("\(count) قناة محمّلة")
        } else {
            parts.append("القنوات غير محمّلة بعد")
        }
        if isVideoSource {
            parts.append("تنبيه: هذا اشتراك الصورة نفسه؛ صوت منه قد يصطدم بحد الاتصال الواحد")
        }
        return parts.joined(separator: " · ")
    }

    private var librariesCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            TVCardTitle(title: "صوتياتي المحفوظة (\(engine.savedAudioVoicesCount) صوتاً)",
                        systemImage: "waveform.badge.plus")

            if engine.audioLibraries.isEmpty {
                Text("لا مكتبات صوتيات محفوظة بعد. استوردها من الإعدادات برابط أو محتوى نصي.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(engine.audioLibraries) { library in
                    HStack(spacing: 18) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(library.name)
                                .font(.title3.bold())
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text("\(library.origin.title) · \(library.voices.count) صوتاً")
                                .font(.headline)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        TVChoiceButton(title: "الأصوات",
                                       systemImage: "list.bullet") {
                            search = ""
                            step = .library(library.id)
                        }
                    }
                    .padding(18)
                    .background(Color.white.opacity(0.05),
                                in: RoundedRectangle(cornerRadius: 16))
                }
            }
        }
        .tvCardStyle()
    }

    private var internalTracksCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            TVCardTitle(title: "مسارات صوت داخل قناة الصورة",
                        systemImage: "waveform")

            if engine.internalAudioTracks.isEmpty {
                Text("لا مسارات داخلية مكتشفة في قناة الصورة الحالية.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(engine.internalAudioTracks) { track in
                    HStack(spacing: 16) {
                        TVChoiceButton(
                            title: track.displayName,
                            systemImage: "waveform",
                            isSelected: engine.useInternalAudio
                                && engine.selectedInternalAudioTrackId == track.id
                        ) {
                            engine.selectInternalAudioTrack(track.id)
                            engine.enableInternalAudio()
                            onClose()
                        }
                        if track.isArabic {
                            Text("عربي")
                                .font(.headline.bold())
                                .foregroundStyle(.green)
                        }
                        Spacer()
                    }
                }
                if engine.useInternalAudio {
                    TVChoiceButton(title: "إيقاف الصوت الداخلي والعودة لصوت خارجي",
                                   systemImage: "speaker.wave.2") {
                        engine.disableInternalAudio()
                        onClose()
                    }
                }
            }
        }
        .tvCardStyle()
    }

    private var directLinkCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            TVCardTitle(title: "رابط صوت مباشر", systemImage: "link")
            HStack(spacing: 16) {
                TextField("https://…", text: $directLink)
                    .font(.title3)
                    .autocorrectionDisabled()
                    .environment(\.layoutDirection, .leftToRight)
                TVChoiceButton(title: "تبديل الصوت",
                               systemImage: "speaker.wave.2.fill") {
                    if engine.switchAudio(toDirectLink: directLink) {
                        onClose()
                    }
                }
            }
            if let message = engine.statusMessage, !message.isEmpty {
                Text(message)
                    .font(.headline)
                    .foregroundStyle(MoalliqTheme.orange)
            }
        }
        .tvCardStyle()
    }

    // MARK: - الخطوة الثانية: قنوات الاشتراك للصوت

    private func channelsStep(sourceId: UUID) -> some View {
        let source = engine.sources.first(where: { $0.id == sourceId })
        return VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 16) {
                TVCardTitle(
                    title: "قنوات صوت من \(source?.name ?? "الاشتراك")",
                    systemImage: "speaker.wave.2.fill"
                )
                if engine.defaultVideoSource?.id == sourceId {
                    Text("هذا اشتراك الصورة نفسه؛ إن كان حدّه اتصالاً واحداً سيحذّرك التطبيق قبل فتح بث ثانٍ منه.")
                        .font(.headline.bold())
                        .foregroundStyle(MoalliqTheme.orange)
                }
                searchField(placeholder: "ابحث بالاسم أو رقم القناة")
                HStack(spacing: 16) {
                    TVChoiceButton(title: "رياضية فقط",
                                   systemImage: "sportscourt",
                                   isSelected: sportsOnly) {
                        sportsOnly = true
                    }
                    TVChoiceButton(title: "كل القنوات",
                                   systemImage: "list.bullet",
                                   isSelected: !sportsOnly) {
                        sportsOnly = false
                    }
                    if engine.channelsBySource[sourceId] == nil, let source {
                        TVChoiceButton(title: "تحميل القنوات",
                                       systemImage: "arrow.down.circle") {
                            engine.loadChannels(for: source)
                        }
                    }
                }
            }
            .tvCardStyle()

            channelsList(sourceId: sourceId)
        }
    }

    @ViewBuilder
    private func channelsList(sourceId: UUID) -> some View {
        if engine.channelsBySource[sourceId] == nil {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("جارٍ تحميل قنوات الاشتراك…")
                        .font(.title3)
                        .foregroundStyle(.white)
                }
                if let message = engine.sourceMessage, !message.isEmpty {
                    Text(message)
                        .font(.headline)
                        .foregroundStyle(MoalliqTheme.orange)
                }
            }
            .tvCardStyle()
        } else if cachedChannels.isEmpty {
            Text(sportsOnly
                 ? "لا قنوات رياضية مطابقة. جرّب «كل القنوات» أو غيّر البحث."
                 : "لا قنوات مطابقة للبحث.")
                .font(.title3)
                .foregroundStyle(.secondary)
                .tvCardStyle()
        } else {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(cachedChannels) { channel in
                    AnyView(channelRow(channel))
                }
                if cachedChannelsHasMore {
                    Text("تظهر أول \(channelLimit) قناة مطابقة فقط؛ ضيّق البحث بالاسم أو الرقم للوصول لبقيتها.")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .padding(.top, 8)
                }
            }
            .tvCardStyle()
        }
    }

    private func channelRow(_ channel: SourceChannel) -> some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(channel.name)
                    .font(.title3)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 10) {
                    if let number = channel.numberLabel {
                        Text(number)
                            .font(.headline.bold())
                            .foregroundStyle(MoalliqTheme.orange)
                    }
                    if let group = channel.group {
                        Text(group)
                            .font(.headline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if isSportsChannel(name: channel.name, group: channel.group) {
                        Text("رياضية")
                            .font(.headline.bold())
                            .foregroundStyle(MoalliqTheme.orange)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            TVChoiceButton(title: "صوت", systemImage: "speaker.wave.2.fill") {
                engine.switchAudio(to: channel)
                onClose()
            }
        }
        .padding(.vertical, 6)
    }

    // MARK: - الخطوة الثانية: أصوات المكتبة

    private func libraryStep(libraryId: UUID) -> some View {
        let library = engine.audioLibraries.first(where: { $0.id == libraryId })
        return VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 16) {
                TVCardTitle(
                    title: "أصوات \(library?.name ?? "المكتبة")",
                    systemImage: "waveform.badge.plus"
                )
                searchField(placeholder: "ابحث بالاسم أو رقم الصوت")
            }
            .tvCardStyle()

            if let library {
                voicesList(library: library)
            } else {
                Text("هذه المكتبة لم تعد موجودة.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .tvCardStyle()
            }
        }
    }

    @ViewBuilder
    private func voicesList(library: AudioFileLibrary) -> some View {
        if cachedVoices.isEmpty {
            Text("لا أصوات مطابقة للبحث في هذه المكتبة.")
                .font(.title3)
                .foregroundStyle(.secondary)
                .tvCardStyle()
        } else {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(cachedVoices) { voice in
                    HStack(spacing: 18) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(voice.name)
                                .font(.title3)
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(tvasVoiceDetail(voice))
                                .font(.headline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        TVChoiceButton(title: "صوت",
                                       systemImage: "speaker.wave.2.fill") {
                            if engine.switchAudio(to: voice, in: library) {
                                onClose()
                            }
                        }
                    }
                    .padding(.vertical, 6)
                }
                if cachedVoicesHasMore {
                    Text("تظهر أول \(voiceLimit) صوتاً مطابقاً فقط؛ ضيّق البحث بالاسم أو الرقم.")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .padding(.top, 8)
                }
            }
            .tvCardStyle()
        }
    }

    private func tvasVoiceDetail(_ voice: AudioVoice) -> String {
        if let subtitle = voice.subtitle, !subtitle.isEmpty {
            return "رقم \(voice.number) · \(subtitle)"
        }
        return "رقم \(voice.number)"
    }

    private func searchField(placeholder: String) -> some View {
        TextField(placeholder, text: $search)
            .font(.title3)
            .autocorrectionDisabled()
    }

    // MARK: - حساب القوائم خارج body

    private func refreshCache() {
        switch step {
        case .sources:
            break
        case .channels(let sourceId):
            refreshChannels(sourceId: sourceId)
        case .library(let libraryId):
            refreshVoices(libraryId: libraryId)
        }
    }

    /// قنوات الاشتراك المختار للصوت فقط: فلتر رياضية افتراضي،
    /// بحث بالاسم أو التصنيف أو الرقم، مطابقة الرقم التامة أولاً،
    /// وحد عرض حتى لا تُرسم آلاف الصفوف على التلفزيون.
    private func refreshChannels(sourceId: UUID) {
        guard let channels = engine.channelsBySource[sourceId] else {
            cachedChannels = []
            cachedChannelsHasMore = false
            return
        }
        let query = tvasNormalizedQuery(search)
        let isNumberQuery = !query.isEmpty && query.allSatisfy { $0.isNumber }
        var exact: [SourceChannel] = []
        var matches: [SourceChannel] = []
        var total = 0

        for channel in channels {
            if sportsOnly,
               !isSportsChannel(name: channel.name, group: channel.group) {
                continue
            }
            let number = channel.channelNumber.map(String.init)
            let streamId = channel.streamId.map(String.init)
            let isExact = isNumberQuery && (number == query || streamId == query)
            let matchesQuery = query.isEmpty
                || isExact
                || channel.name.localizedCaseInsensitiveContains(query)
                || (channel.group?.localizedCaseInsensitiveContains(query) ?? false)
                || (isNumberQuery
                    && ((number?.hasPrefix(query) ?? false)
                        || (streamId?.hasPrefix(query) ?? false)))
            guard matchesQuery else { continue }

            total += 1
            if isExact {
                if exact.count < channelLimit { exact.append(channel) }
            } else if matches.count < channelLimit {
                matches.append(channel)
            }
            if !isNumberQuery, total > channelLimit { break }
            if exact.count >= channelLimit, matches.count >= channelLimit { break }
        }

        cachedChannels = Array((exact + matches).prefix(channelLimit))
        cachedChannelsHasMore = total > cachedChannels.count
    }

    private func refreshVoices(libraryId: UUID) {
        guard let library = engine.audioLibraries
            .first(where: { $0.id == libraryId }) else {
            cachedVoices = []
            cachedVoicesHasMore = false
            return
        }
        let query = tvasNormalizedQuery(search)
        let isNumberQuery = !query.isEmpty && query.allSatisfy { $0.isNumber }
        var exact: [AudioVoice] = []
        var matches: [AudioVoice] = []
        var total = 0

        for voice in library.voices {
            let isExact = isNumberQuery && String(voice.number) == query
            let matchesQuery = query.isEmpty
                || isExact
                || voice.name.localizedCaseInsensitiveContains(query)
                || (voice.subtitle?.localizedCaseInsensitiveContains(query) ?? false)
                || (isNumberQuery && String(voice.number).hasPrefix(query))
            guard matchesQuery else { continue }

            total += 1
            if isExact {
                if exact.count < voiceLimit { exact.append(voice) }
            } else if matches.count < voiceLimit {
                matches.append(voice)
            }
            if total > voiceLimit, exact.count + matches.count >= voiceLimit {
                break
            }
        }

        cachedVoices = Array((exact + matches).prefix(voiceLimit))
        cachedVoicesHasMore = total > cachedVoices.count
    }
}

/// توحيد الأرقام العربية المشرقية (٠-٩) والممتدة (۰-۹) إلى لاتينية،
/// حتى يعمل البحث برقم القناة أو الصوت بأي لوحة مفاتيح.
func tvasNormalizedQuery(_ text: String) -> String {
    let digits: [Character: Character] = [
        "٠": "0", "١": "1", "٢": "2", "٣": "3", "٤": "4",
        "٥": "5", "٦": "6", "٧": "7", "٨": "8", "٩": "9",
        "۰": "0", "۱": "1", "۲": "2", "۳": "3", "۴": "4",
        "۵": "5", "۶": "6", "۷": "7", "۸": "8", "۹": "9"
    ]
    return String(text.trimmingCharacters(in: .whitespacesAndNewlines)
        .map { digits[$0] ?? $0 })
}
