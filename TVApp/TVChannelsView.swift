import SwiftUI

/// تبويب تصفح القنوات على Apple TV.
private enum TVChannelTab: String, CaseIterable, Identifiable {
    case all
    case favorites
    case recent

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "الكل"
        case .favorites: return "المفضلة"
        case .recent: return "مؤخراً"
        }
    }

    var systemImage: String {
        switch self {
        case .all: return "tv"
        case .favorites: return "star.fill"
        case .recent: return "clock.arrow.circlepath"
        }
    }
}

/// صفحة القنوات على Apple TV: اختيار مصدر، بحث، تصنيفات، فلتر
/// رياضية بعدّاد، وتبويب الكل/المفضلة/مؤخراً.
/// القائمة المفلترة والعدّاد الرياضي يُحسبان ويُخزّنان خارج
/// body عند تغيّر channelsRevision أو المصدر أو البحث أو
/// الفلاتر فقط، حتى لا تُفلتر آلاف القنوات عند كل حركة ريموت.
struct TVChannelsView: View {
    @ObservedObject var engine: MatchEngine
    let onOpenPlayer: () -> Void

    @State private var selectedSourceId: UUID?
    @State private var tab: TVChannelTab = .all
    @State private var searchText = ""
    @State private var categoryFilter: String?
    @State private var sportsOnly = false
    @State private var displayLimit = 40
    @State private var cachedChannels: [SourceChannel] = []
    @State private var cachedSportsCount = 0
    @State private var cachedFavorites: [SavedChannel] = []
    @State private var cachedRecent: [SavedChannel] = []

    private var selectedSource: IPTVSource? {
        engine.sources.first(where: { $0.id == selectedSourceId })
    }

    private var categories: [XtreamCategory] {
        guard let selectedSourceId else { return [] }
        return engine.categoriesBySource[selectedSourceId] ?? []
    }

    var body: some View {
        TVPageView(
            title: "القنوات",
            subtitle: "اختر قناة الصورة من مصدرها، ثم قناة التعليق من مصدرها",
            content: AnyView(
                VStack(alignment: .leading, spacing: 28) {
                    AnyView(sourceCard)
                    AnyView(TVSelectionSummaryView(engine: engine))
                    AnyView(browseCard)
                }
            )
        )
        .onAppear {
            ensureSelectedSource()
            loadSelectedSourceIfNeeded()
            refreshCache()
        }
        .onChange(of: engine.channelsRevision) { _, _ in refreshCache() }
        .onChange(of: engine.favoriteChannels) { _, _ in refreshCache() }
        .onChange(of: engine.recentChannels) { _, _ in refreshCache() }
        .onChange(of: searchText) { _, _ in
            displayLimit = 40
            refreshCache()
        }
        .onChange(of: categoryFilter) { _, _ in
            displayLimit = 40
            refreshCache()
        }
        .onChange(of: sportsOnly) { _, _ in
            displayLimit = 40
            refreshCache()
        }
        .onChange(of: tab) { _, _ in displayLimit = 40 }
    }

    // MARK: - اختيار المصدر

    private var sourceCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            TVCardTitle(title: "مصدر القنوات", systemImage: "server.rack")

            if engine.sources.isEmpty {
                Text("لا مصادر محفوظة بعد. أضف اشتراك Xtream أو قائمة M3U من تبويب الإعدادات لتظهر قنواته هنا.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 16) {
                        ForEach(engine.sources) { source in
                            AnyView(TVChoiceButton(
                                title: sourceTitle(source),
                                systemImage: source.kind == .xtream
                                    ? "server.rack" : "list.bullet.rectangle",
                                isSelected: source.id == selectedSourceId
                            ) {
                                selectSource(source)
                            })
                        }
                    }
                    .padding(.vertical, 6)
                }

                if let source = selectedSource {
                    AnyView(sourceStatus(source))
                }
            }

            if let message = engine.sourceMessage, !message.isEmpty {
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

    private func sourceStatus(_ source: IPTVSource) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Text("\(source.name) · \(source.kind.title)")
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                if let role = engine.sourceRoleText(source) {
                    Text(role)
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
                if let maxConnections = source.maxConnections {
                    Text("حد الاتصالات: \(maxConnections)")
                        .font(.headline)
                        .foregroundStyle(maxConnections <= 1
                                         ? Color.orange : Color.secondary)
                }
            }

            if engine.loadingSourceId == source.id {
                HStack(spacing: 14) {
                    ProgressView()
                    Text("جارٍ تحميل قنوات «\(source.name)»…")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            } else if engine.channelsBySource[source.id] == nil {
                HStack(spacing: 18) {
                    TVChoiceButton(title: "تحميل قنوات المصدر",
                                   systemImage: "arrow.down.circle.fill") {
                        engine.loadChannels(for: source)
                    }
                    .disabled(engine.loadingSourceId != nil)
                    Text("قنوات هذا المصدر غير محمّلة في هذه الجلسة بعد.")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
            } else {
                HStack(spacing: 18) {
                    TVChoiceButton(title: "إعادة تحميل القنوات",
                                   systemImage: "arrow.clockwise") {
                        engine.loadChannels(for: source)
                    }
                    .disabled(engine.loadingSourceId != nil)
                    if let count = engine.channelCount(for: source) {
                        Text("\(count) قناة محمّلة")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func ensureSelectedSource() {
        if let selectedSourceId,
           engine.sources.contains(where: { $0.id == selectedSourceId }) {
            return
        }
        selectedSourceId = engine.defaultVideoSource?.id
            ?? engine.sources.first?.id
    }

    private func selectSource(_ source: IPTVSource) {
        selectedSourceId = source.id
        categoryFilter = nil
        displayLimit = 40
        tab = .all
        if engine.channelsBySource[source.id] == nil,
           engine.loadingSourceId == nil {
            engine.loadChannels(for: source)
        }
        refreshCache()
    }

    private func loadSelectedSourceIfNeeded() {
        guard let source = selectedSource,
              engine.channelsBySource[source.id] == nil,
              engine.loadingSourceId == nil else { return }
        engine.loadChannels(for: source)
    }

    // MARK: - البحث والفلاتر والقائمة

    private var browseCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            TVCardTitle(title: "تصفح القنوات", systemImage: "tv")

            HStack(spacing: 16) {
                ForEach(TVChannelTab.allCases) { item in
                    AnyView(TVChoiceButton(
                        title: tabTitle(item),
                        systemImage: item.systemImage,
                        isSelected: item == tab
                    ) {
                        tab = item
                    })
                }
            }

            TextField("ابحث باسم القناة أو تصنيفها", text: $searchText)
                .font(.title3)
                .padding(.horizontal, 22)
                .padding(.vertical, 16)
                .background(Color.white.opacity(0.08),
                            in: RoundedRectangle(cornerRadius: 16))

            if tab == .all {
                AnyView(allFilters)
            }

            AnyView(channelList)
        }
        .tvCardStyle()
    }

    private func tabTitle(_ item: TVChannelTab) -> String {
        switch item {
        case .all:
            return item.title
        case .favorites:
            return "\(item.title) (\(engine.favoriteChannels.count))"
        case .recent:
            return "\(item.title) (\(engine.recentChannels.count))"
        }
    }

    private var allFilters: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 18) {
                TVChoiceButton(
                    title: "القنوات الرياضية فقط (\(cachedSportsCount))",
                    systemImage: "sportscourt",
                    isSelected: sportsOnly
                ) {
                    sportsOnly.toggle()
                }
                Text("تُستخرج من أسماء القنوات وتصنيفاتها")
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }

            if !categories.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 14) {
                        AnyView(TVChoiceButton(
                            title: "كل التصنيفات",
                            systemImage: "square.grid.2x2",
                            isSelected: categoryFilter == nil
                        ) {
                            categoryFilter = nil
                        })
                        ForEach(categories) { category in
                            AnyView(TVChoiceButton(
                                title: category.name,
                                isSelected: categoryFilter == category.name
                            ) {
                                categoryFilter = category.name
                            })
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
    }

    private var channelList: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch tab {
            case .all:
                AnyView(allChannelsList)
            case .favorites:
                AnyView(savedList(
                    items: cachedFavorites,
                    emptyText: "لا قنوات مفضلة بعد. اضغط نجمة أي قناة في تبويب «الكل» لإضافتها هنا."
                ))
            case .recent:
                AnyView(savedList(
                    items: cachedRecent,
                    emptyText: "لا قنوات حديثة بعد. القنوات التي تختارها للصورة أو الصوت تظهر هنا."
                ))
            }
        }
    }

    private var allChannelsList: some View {
        VStack(alignment: .leading, spacing: 12) {
            if engine.sources.isEmpty {
                emptyText("أضف مصدراً من الإعدادات أولاً.")
            } else if let source = selectedSource,
                      engine.channelsBySource[source.id] == nil {
                if engine.loadingSourceId == source.id {
                    HStack(spacing: 14) {
                        ProgressView()
                        Text("جارٍ تحميل قنوات «\(source.name)»…")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 12)
                } else {
                    emptyText("قنوات «\(source.name)» غير محمّلة بعد. اضغط «تحميل قنوات المصدر» في الأعلى.")
                }
            } else if cachedChannels.isEmpty {
                emptyText("لا قنوات تطابق البحث أو الفلاتر الحالية. جرّب إلغاء فلتر الرياضية أو تغيير التصنيف.")
            } else {
                Text("عرض \(min(displayLimit, cachedChannels.count)) من \(cachedChannels.count) قناة")
                    .font(.headline)
                    .foregroundStyle(.secondary)

                ForEach(Array(cachedChannels.prefix(displayLimit))) { channel in
                    AnyView(TVChannelRowView(
                        engine: engine,
                        channel: channel,
                        onPickVideo: {
                            engine.selectChannel(channel, as: .video)
                            onOpenPlayer()
                        },
                        onPickAudio: {
                            engine.selectChannel(channel, as: .audio)
                        }
                    ))
                }

                if cachedChannels.count > displayLimit {
                    TVChoiceButton(
                        title: "المزيد (\(cachedChannels.count - displayLimit) متبقية)",
                        systemImage: "chevron.down.circle"
                    ) {
                        displayLimit += 40
                    }
                }
            }
        }
    }

    private func savedList(items: [SavedChannel],
                           emptyText: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if items.isEmpty {
                Text(searchText.trimmingCharacters(in: .whitespaces).isEmpty
                     ? emptyText
                     : "لا نتائج تطابق البحث الحالي.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 12)
            } else {
                Text("عرض \(min(displayLimit, items.count)) من \(items.count) قناة")
                    .font(.headline)
                    .foregroundStyle(.secondary)

                ForEach(Array(items.prefix(displayLimit))) { item in
                    AnyView(TVSavedChannelRowView(
                        engine: engine,
                        item: item,
                        onPickVideo: {
                            engine.selectSavedChannel(item, as: .video)
                            onOpenPlayer()
                        },
                        onPickAudio: {
                            engine.selectSavedChannel(item, as: .audio)
                        }
                    ))
                }

                if items.count > displayLimit {
                    TVChoiceButton(
                        title: "المزيد (\(items.count - displayLimit) متبقية)",
                        systemImage: "chevron.down.circle"
                    ) {
                        displayLimit += 40
                    }
                }
            }
        }
    }

    private func emptyText(_ text: String) -> some View {
        Text(text)
            .font(.title3)
            .foregroundStyle(.secondary)
            .padding(.vertical, 12)
    }

    /// حساب واحد خارج body يمر على قنوات المصدر مرة واحدة:
    /// العدّاد الرياضي والقائمة المفلترة (رياضية/تصنيف/بحث)
    /// والمفضلة والمؤخراً المفلترتان بالبحث، معاً.
    private func refreshCache() {
        let query = searchText.trimmingCharacters(in: .whitespaces)

        cachedFavorites = filteredSaved(engine.favoriteChannels, query: query)
        cachedRecent = filteredSaved(engine.recentChannels, query: query)

        guard let selectedSourceId,
              let channels = engine.channelsBySource[selectedSourceId] else {
            cachedChannels = []
            cachedSportsCount = 0
            return
        }

        var sportsCount = 0
        var filtered: [SourceChannel] = []
        filtered.reserveCapacity(min(channels.count, 512))
        for channel in channels {
            let sports = isSportsChannel(name: channel.name,
                                         group: channel.group)
            if sports { sportsCount += 1 }
            if sportsOnly, !sports { continue }
            if let categoryFilter, channel.group != categoryFilter {
                continue
            }
            if !query.isEmpty,
               !channel.name.localizedCaseInsensitiveContains(query),
               !(channel.group?.localizedCaseInsensitiveContains(query) ?? false) {
                continue
            }
            filtered.append(channel)
        }
        cachedSportsCount = sportsCount
        cachedChannels = filtered
    }

    private func filteredSaved(_ items: [SavedChannel],
                               query: String) -> [SavedChannel] {
        guard !query.isEmpty else { return items }
        return items.filter { item in
            item.name.localizedCaseInsensitiveContains(query)
                || (item.group?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }
}
