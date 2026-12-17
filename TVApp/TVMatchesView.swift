import SwiftUI

/// صفحة مباريات اليوم على Apple TV: اختيار مصدر Xtream، تحميل
/// الدليل، بحث وفلاتر، وفتح مباراة لاختيار قناة الصورة وقناة
/// التعليق من قنواتها الناقلة.
/// القائمة المفلترة تُحسب وتُخزّن خارج body عند تغيّر
/// matchesRevision أو البحث أو الفلتر فقط، حتى لا تُفلتر
/// مباريات اليوم كاملة عند كل إعادة رسم أو حركة ريموت.
struct TVMatchesView: View {
    @ObservedObject var engine: MatchEngine
    let onOpenPlayer: () -> Void

    @State private var selectedSourceId: UUID?
    @State private var searchText = ""
    @State private var filter: MatchFilter = .today
    @State private var displayLimit = 30
    @State private var cachedMatches: [MatchEvent] = []
    @State private var showDetail = false

    private var selectedSource: IPTVSource? {
        engine.xtreamSources.first(where: { $0.id == selectedSourceId })
    }

    var body: some View {
        TVPageView(
            title: "مباريات اليوم",
            subtitle: "اختر المباراة، ثم قناة الصورة وقناة التعليق العربي",
            content: AnyView(
                VStack(alignment: .leading, spacing: 28) {
                    AnyView(sourceCard)
                    AnyView(TVSelectionSummaryView(engine: engine))
                    AnyView(matchesCard)
                }
            )
        )
        .onAppear {
            ensureSelectedSource()
            refreshCache()
        }
        .onChange(of: engine.matchesRevision) { _, _ in refreshCache() }
        .onChange(of: engine.showAllProgrammes) { _, _ in refreshCache() }
        .onChange(of: searchText) { _, _ in
            displayLimit = 30
            refreshCache()
        }
        .onChange(of: filter) { _, _ in
            displayLimit = 30
            refreshCache()
        }
        .sheet(isPresented: $showDetail) {
            AnyView(TVMatchDetailView(
                engine: engine,
                sourceId: selectedSourceId,
                onOpenPlayer: {
                    showDetail = false
                    onOpenPlayer()
                }
            ))
        }
    }

    // MARK: - اختيار المصدر والتحميل

    private var sourceCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            TVCardTitle(title: "مصدر دليل البرامج", systemImage: "antenna.radiowaves.left.and.right")

            if engine.xtreamSources.isEmpty {
                Text("لا يوجد اشتراك Xtream محفوظ بعد. أضف اشتراكك من تبويب الإعدادات، فمباريات اليوم تُبنى من دليل برامج اشتراكك وتظهر قنواتها الناقلة بأرقامها ولغاتها.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 16) {
                        ForEach(engine.xtreamSources) { source in
                            AnyView(TVChoiceButton(
                                title: sourceTitle(source),
                                systemImage: "server.rack",
                                isSelected: source.id == selectedSourceId
                            ) {
                                selectedSourceId = source.id
                            })
                        }
                    }
                    .padding(.vertical, 6)
                }

                if let source = selectedSource,
                   let role = engine.sourceRoleText(source) {
                    Text(role)
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 18) {
                    TVChoiceButton(
                        title: engine.isLoadingMatches
                            ? "جارٍ تحميل مباريات اليوم…"
                            : "تحميل مباريات اليوم",
                        systemImage: "arrow.down.circle.fill",
                        isSelected: false
                    ) {
                        if let source = selectedSource {
                            engine.loadMatches(source: source)
                        }
                    }
                    .disabled(engine.isLoadingMatches || selectedSource == nil)

                    TVChoiceButton(
                        title: "إظهار كل برامج اليوم",
                        systemImage: "list.bullet.rectangle",
                        isSelected: engine.showAllProgrammes
                    ) {
                        engine.showAllProgrammes.toggle()
                    }

                    if engine.isLoadingMatches {
                        ProgressView()
                    }
                }

                Text("الافتراضي: المباريات الرياضية المرجحة فقط. فعّل «كل برامج اليوم» إن لم تجد مباراتك.")
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }

            if let message = engine.matchesMessage, !message.isEmpty {
                Text(message)
                    .font(.title3)
                    .foregroundStyle(.orange)
            }
        }
        .tvCardStyle()
    }

    private func sourceTitle(_ source: IPTVSource) -> String {
        if let count = engine.channelCount(for: source) {
            return "\(source.name) · \(count) قناة"
        }
        return source.name
    }

    private func ensureSelectedSource() {
        if let selectedSourceId,
           engine.xtreamSources.contains(where: { $0.id == selectedSourceId }) {
            return
        }
        if let preferred = engine.defaultVideoSource,
           preferred.kind == .xtream {
            selectedSourceId = preferred.id
        } else {
            selectedSourceId = engine.xtreamSources.first?.id
        }
    }

    // MARK: - البحث والفلاتر والقائمة

    private var matchesCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            TVCardTitle(title: "المباريات", systemImage: "sportscourt")

            TextField("ابحث باسم فريق أو قناة ناقلة", text: $searchText)
                .font(.title3)
                .padding(.horizontal, 22)
                .padding(.vertical, 16)
                .background(Color.white.opacity(0.08),
                            in: RoundedRectangle(cornerRadius: 16))

            HStack(spacing: 16) {
                ForEach(MatchFilter.allCases) { item in
                    AnyView(TVChoiceButton(
                        title: item.title,
                        systemImage: filterIcon(item),
                        isSelected: item == filter
                    ) {
                        filter = item
                    })
                }
            }

            AnyView(matchesList)
        }
        .tvCardStyle()
    }

    private func filterIcon(_ item: MatchFilter) -> String {
        switch item {
        case .now: return "dot.radiowaves.left.and.right"
        case .today: return "calendar"
        case .upcoming: return "clock"
        case .all: return "list.bullet"
        }
    }

    private var matchesList: some View {
        VStack(alignment: .leading, spacing: 14) {
            if engine.isLoadingMatches {
                HStack(spacing: 14) {
                    ProgressView()
                    Text("جارٍ قراءة دليل برامج اليوم وتجميع المباريات وقنواتها…")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 12)
            } else if engine.visibleMatches.isEmpty {
                Text(engine.xtreamSources.isEmpty
                     ? "أضف اشتراك Xtream من الإعدادات أولاً."
                     : "لا مباريات محمّلة بعد. اختر مصدرك واضغط «تحميل مباريات اليوم».")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 12)
            } else if cachedMatches.isEmpty {
                Text("لا نتائج تطابق البحث أو الفلتر الحالي. جرّب فلتر «الكل» أو فعّل «إظهار كل برامج اليوم».")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 12)
            } else {
                Text("عرض \(min(displayLimit, cachedMatches.count)) من \(cachedMatches.count) مباراة")
                    .font(.headline)
                    .foregroundStyle(.secondary)

                ForEach(Array(cachedMatches.prefix(displayLimit))) { match in
                    AnyView(TVMatchRowView(match: match) {
                        engine.openMatch(match)
                        showDetail = true
                    })
                }

                if cachedMatches.count > displayLimit {
                    TVChoiceButton(
                        title: "المزيد (\(cachedMatches.count - displayLimit) متبقية)",
                        systemImage: "chevron.down.circle"
                    ) {
                        displayLimit += 30
                    }
                }
            }
        }
    }

    /// حساب واحد خارج body: فلتر الوقت ثم البحث في العنوان
    /// وأسماء القنوات الناقلة، بنفس معاني فلاتر نسخة آيفون.
    private func refreshCache() {
        let now = Date()
        let endOfToday = Calendar.current.date(
            byAdding: .day, value: 1,
            to: Calendar.current.startOfDay(for: now)
        ) ?? now.addingTimeInterval(24 * 60 * 60)

        var result = engine.visibleMatches.filter { match in
            switch filter {
            case .now:
                return match.isLive(now: now)
            case .today:
                return !match.hasEnded(now: now) && match.start < endOfToday
            case .upcoming:
                return match.start > now
                    && match.start < now.addingTimeInterval(6 * 60 * 60)
            case .all:
                return true
            }
        }

        let query = searchText.trimmingCharacters(in: .whitespaces)
        if !query.isEmpty {
            result = result.filter { match in
                match.title.localizedCaseInsensitiveContains(query)
                    || match.entries.contains {
                        $0.channel.name.localizedCaseInsensitiveContains(query)
                    }
            }
        }
        cachedMatches = result
    }
}

/// صف مباراة واحد قابل للتركيز: العنوان والحالة وعدد القنوات
/// الناقلة ولغات التعليق المرجحة.
private struct TVMatchRowView: View {
    let match: MatchEvent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 18) {
                Image(systemName: match.isLive()
                      ? "dot.radiowaves.left.and.right"
                      : "sportscourt")
                    .font(.title2)
                    .foregroundStyle(match.isLive() ? Color.green : Color.secondary)

                VStack(alignment: .leading, spacing: 6) {
                    Text(match.title)
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Text(tvMatchStatusText(match))
                        .font(.headline)
                        .foregroundStyle(match.isLive() ? Color.green : Color.secondary)
                    Text("\(match.entries.count) قناة ناقلة · لغات مرجحة: \(languagesText)")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.left")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 10)
        }
        .buttonStyle(.card)
    }

    private var languagesText: String {
        var seen: [String] = []
        for entry in match.entries where !seen.contains(entry.languageGuess) {
            seen.append(entry.languageGuess)
        }
        return seen.isEmpty ? "غير معروف" : seen.joined(separator: "، ")
    }
}

/// تفاصيل مباراة مفتوحة: قنواتها الناقلة برقمها وتصنيفها ولغتها
/// المرجحة، وزرا صورة/صوت لكل قناة، وإضافة قناة يدوياً بالبحث
/// من قنوات المصدر وإزالة المضافة يدوياً.
private struct TVMatchDetailView: View {
    @ObservedObject var engine: MatchEngine
    let sourceId: UUID?
    let onOpenPlayer: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var addSearchText = ""
    @State private var cachedAddResults: [SourceChannel] = []

    private var source: IPTVSource? {
        engine.sources.first(where: { $0.id == sourceId })
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                if let match = engine.currentMatch {
                    TVSectionTitle(
                        title: match.title,
                        subtitle: tvMatchStatusText(match)
                    )
                    AnyView(TVSelectionSummaryView(engine: engine))
                    AnyView(entriesCard(match))
                    AnyView(addChannelCard)
                } else {
                    TVSectionTitle(
                        title: "لا مباراة مفتوحة",
                        subtitle: "ارجع لقائمة المباريات واختر مباراة"
                    )
                }

                HStack(spacing: 18) {
                    TVChoiceButton(title: "فتح المشغّل",
                                   systemImage: "play.rectangle.fill",
                                   action: onOpenPlayer)
                    TVChoiceButton(title: "إغلاق",
                                   systemImage: "xmark.circle") {
                        dismiss()
                    }
                }
            }
            .padding(.horizontal, 64)
            .padding(.vertical, 40)
        }
        .background(MoalliqTheme.pageBackground.ignoresSafeArea())
        .onAppear { refreshAddCache() }
        .onChange(of: addSearchText) { _, _ in refreshAddCache() }
        .onChange(of: engine.channelsRevision) { _, _ in refreshAddCache() }
        .onChange(of: engine.currentMatch) { _, _ in refreshAddCache() }
    }

    private func entriesCard(_ match: MatchEvent) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            TVCardTitle(title: "القنوات الناقلة (\(match.entries.count))",
                        systemImage: "tv")

            Text("الصورة تشتغل مباشرة وتنقلك للمشغّل. الصوت يبدّل التعليق دون إيقاف الصورة. اللغة تخمين من اسم القناة وتصنيفها.")
                .font(.headline)
                .foregroundStyle(.secondary)

            if match.entries.isEmpty {
                Text("لا قنوات مرتبطة بهذه المباراة في الدليل. أضف قناة يدوياً بالبحث أسفل الصفحة.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(match.entries) { entry in
                    AnyView(TVMatchEntryRowView(
                        engine: engine,
                        entry: entry,
                        onPickVideo: {
                            engine.selectChannel(entry.channel, as: .video)
                            onOpenPlayer()
                        },
                        onPickAudio: {
                            engine.switchAudio(to: entry.channel)
                        },
                        onRemove: entry.addedManually
                            ? { engine.removeEntryFromCurrentMatch(entry) }
                            : nil
                    ))
                }
            }
        }
        .tvCardStyle()
    }

    private var addChannelCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            TVCardTitle(title: "إضافة قناة يدوياً",
                        systemImage: "plus.circle.fill")

            Text("إن أخطأ الدليل في ربط قناة بهذه المباراة، ابحث عنها في قنوات المصدر وأضفها.")
                .font(.headline)
                .foregroundStyle(.secondary)

            if let source {
                if engine.channelsBySource[source.id] == nil {
                    HStack(spacing: 18) {
                        TVChoiceButton(
                            title: "تحميل قنوات «\(source.name)»",
                            systemImage: "arrow.down.circle"
                        ) {
                            engine.loadChannels(for: source)
                        }
                        .disabled(engine.loadingSourceId != nil)
                        if engine.loadingSourceId == source.id {
                            ProgressView()
                        }
                    }
                } else {
                    TextField("ابحث باسم القناة أو تصنيفها",
                              text: $addSearchText)
                        .font(.title3)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 16)
                        .background(Color.white.opacity(0.08),
                                    in: RoundedRectangle(cornerRadius: 16))

                    AnyView(addResultsList)
                }
            } else {
                Text("اختر مصدر الدليل من صفحة المباريات أولاً.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }

            if let message = engine.sourceMessage, !message.isEmpty {
                Text(message)
                    .font(.headline)
                    .foregroundStyle(.orange)
            }
        }
        .tvCardStyle()
    }

    private var addResultsList: some View {
        VStack(alignment: .leading, spacing: 12) {
            if addSearchText.trimmingCharacters(in: .whitespaces).isEmpty {
                Text("اكتب جزءاً من اسم القناة لتظهر النتائج.")
                    .font(.headline)
                    .foregroundStyle(.secondary)
            } else if cachedAddResults.isEmpty {
                Text("لا قنوات تطابق البحث، أو كل النتائج مضافة للمباراة أصلاً.")
                    .font(.headline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(cachedAddResults) { channel in
                    AnyView(HStack(spacing: 18) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(channel.name)
                                .font(.title3)
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(channelSubtitle(channel))
                                .font(.headline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        TVChoiceButton(title: "إضافة",
                                       systemImage: "plus.circle") {
                            engine.addChannelToCurrentMatch(channel)
                        }
                    }
                    .padding(.vertical, 6))
                }
            }
        }
    }

    private func channelSubtitle(_ channel: SourceChannel) -> String {
        [channel.numberLabel, channel.group]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    /// نتائج الإضافة اليدوية تُحسب خارج body عند تغيّر البحث
    /// أو قنوات المصدر أو قنوات المباراة الحالية فقط، بحد 30.
    private func refreshAddCache() {
        let query = addSearchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty,
              let sourceId,
              let channels = engine.channelsBySource[sourceId] else {
            cachedAddResults = []
            return
        }
        let existingIds = Set(
            (engine.currentMatch?.entries ?? []).map { $0.channel.id }
        )
        var result: [SourceChannel] = []
        for channel in channels {
            if existingIds.contains(channel.id) { continue }
            if channel.name.localizedCaseInsensitiveContains(query)
                || (channel.group?.localizedCaseInsensitiveContains(query) ?? false) {
                result.append(channel)
                if result.count >= 30 { break }
            }
        }
        cachedAddResults = result
    }
}

/// صف قناة ناقلة واحدة: الرقم والاسم والتصنيف واللغة المرجحة،
/// وزرا صورة/صوت، وزر إزالة للمضافة يدوياً فقط.
private struct TVMatchEntryRowView: View {
    @ObservedObject var engine: MatchEngine
    let entry: MatchChannelEntry
    let onPickVideo: () -> Void
    let onPickAudio: () -> Void
    let onRemove: (() -> Void)?

    var body: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.channel.name)
                    .font(.title3)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 10) {
                    if let number = entry.channel.numberLabel {
                        Text(number)
                            .font(.headline.bold())
                            .foregroundStyle(MoalliqTheme.orange)
                    }
                    if let group = entry.channel.group {
                        Text(group)
                            .font(.headline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Text("لغة مرجحة: \(entry.languageGuess)")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                    if entry.addedManually {
                        Text("مضافة يدوياً")
                            .font(.headline.bold())
                            .foregroundStyle(.orange)
                    }
                }
                if entry.programmeTitle != engine.currentMatch?.title {
                    Text(entry.programmeTitle)
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let onRemove {
                TVChoiceButton(title: "إزالة",
                               systemImage: "trash",
                               action: onRemove)
            }
            TVChoiceButton(title: "صورة", systemImage: "tv",
                           action: onPickVideo)
            TVChoiceButton(title: "صوت",
                           systemImage: "speaker.wave.2.fill",
                           action: onPickAudio)
        }
        .padding(.vertical, 8)
    }
}
