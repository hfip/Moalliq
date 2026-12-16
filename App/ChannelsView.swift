import SwiftUI

extension ContentView {
    var selectedSource: IPTVSource? {
        if let selectedSourceId,
           let source = engine.sources.first(where: { $0.id == selectedSourceId }) {
            return source
        }
        return engine.sources.first
    }

    /// مفتاح مدخلات قائمة القنوات: حسابه رخيص، وتغيّره وحده يعيد
    /// حساب القائمة المفلترة والعدّاد الرياضي خارج مسار الرسم.
    var channelCacheInputKey: String {
        [selectedSource?.id.uuidString ?? "-",
         String(engine.channelsRevision),
         sportsOnly ? "1" : "0",
         categoryFilter ?? "-",
         channelSearch].joined(separator: "|")
    }

    /// حساب واحد يمر على قنوات المصدر مرة واحدة: العدّاد الرياضي
    /// والقائمة المفلترة معاً، والتصنيف نفسه مخزّن في Models.
    /// يُستدعى عند تغيّر البيانات أو البحث أو الفلتر فقط.
    func refreshChannelCache() {
        guard let source = selectedSource,
              let channels = engine.channelsBySource[source.id] else {
            cachedFilteredChannels = []
            cachedSportsChannelCount = 0
            return
        }
        let query = channelSearch.trimmingCharacters(in: .whitespaces)
        var sportsCount = 0
        var filtered: [SourceChannel] = []
        filtered.reserveCapacity(min(channels.count, 512))
        for channel in channels {
            let sports = isSportsChannel(name: channel.name, group: channel.group)
            if sports { sportsCount += 1 }
            if sportsOnly, !sports { continue }
            if let categoryFilter, channel.group != categoryFilter { continue }
            if !query.isEmpty,
               !channel.name.localizedCaseInsensitiveContains(query),
               !(channel.group?.localizedCaseInsensitiveContains(query) ?? false) {
                continue
            }
            filtered.append(channel)
        }
        cachedSportsChannelCount = sportsCount
        cachedFilteredChannels = filtered
    }

    var browsedChannels: [SourceChannel] {
        Array(cachedFilteredChannels.prefix(200))
    }

    var channelsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("قنوات المصدر")

            selectionSummary

            if engine.sources.isEmpty {
                Text("أضف مصدراً من الإعدادات لتظهر قنواته هنا.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button {
                    selectedTab = .settings
                } label: {
                    Label("إضافة مصدر من الإعدادات", systemImage: "gearshape")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            } else {
                Picker("المصدر", selection: Binding(
                    get: { selectedSource?.id },
                    set: { newValue in
                        selectedSourceId = newValue
                        categoryFilter = nil
                        if let newValue,
                           let source = engine.sources.first(where: { $0.id == newValue }),
                           engine.channelsBySource[newValue] == nil {
                            engine.loadChannels(for: source)
                        }
                    }
                )) {
                    ForEach(engine.sources) { source in
                        Text(engine.sourceRoleText(source).map { "\(source.name) — \($0)" }
                             ?? source.name)
                            .tag(Optional(source.id))
                    }
                }
                .pickerStyle(.menu)

                HStack(spacing: 8) {
                    Button {
                        if let source = engine.defaultVideoSource {
                            selectedSourceId = source.id
                            categoryFilter = nil
                            if engine.channelsBySource[source.id] == nil {
                                engine.loadChannels(for: source)
                            }
                        }
                    } label: {
                        Label("تصفح مصدر الصورة", systemImage: "tv")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    Button {
                        if let source = engine.defaultAudioSource {
                            selectedSourceId = source.id
                            categoryFilter = nil
                            sportsOnly = true
                            if engine.channelsBySource[source.id] == nil {
                                engine.loadChannels(for: source)
                            }
                        }
                    } label: {
                        Label("تصفح مصدر الصوت", systemImage: "speaker.wave.2")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                if engine.sources.count >= 2,
                   engine.defaultVideoSource?.id != engine.defaultAudioSource?.id {
                    Text("الصورة من «\(engine.defaultVideoSource?.name ?? "")» والصوت من «\(engine.defaultAudioSource?.name ?? "")»: اتصال واحد في كل اشتراك. اختر الصورة من مصدرها ثم بدّل لمصدر الصوت واختر التعليق.")
                        .font(.caption)
                        .foregroundStyle(.green)
                } else if engine.sources.count == 1 {
                    Text("عندك مصدر واحد؛ إن كان حدّه اتصالاً واحداً فأضف اشتراكاً ثانياً من الإعدادات وعيّنه مصدر الصوت الافتراضي.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                Picker("عرض القنوات", selection: $channelTab) {
                    Text("الكل").tag(0)
                    Text("المفضلة").tag(1)
                    Text("مؤخراً").tag(2)
                }
                .pickerStyle(.segmented)

                Button {
                    sportsOnly.toggle()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: sportsOnly ? "checkmark.circle.fill" : "sportscourt")
                        Text("القنوات الرياضية")
                            .font(.subheadline.bold())
                        Text("\(cachedSportsChannelCount) قناة")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(sportsOnly ? "مفعّل" : "استخراج من الأسماء")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(sportsOnly
                                ? MoalliqTheme.pink.opacity(0.18)
                                : Color.white.opacity(0.05),
                                in: RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(sportsOnly ? MoalliqTheme.pink : Color.white.opacity(0.09),
                                    lineWidth: 1)
                    )
                    .foregroundStyle(.white)
                }
                .disabled(selectedSource.flatMap { engine.channelsBySource[$0.id] } == nil)

                if channelTab == 0 {
                    if let source = selectedSource,
                       let categories = engine.categoriesBySource[source.id],
                       !categories.isEmpty {
                        Picker("التصنيف", selection: $categoryFilter) {
                            Text("كل التصنيفات").tag(String?.none)
                            ForEach(categories) { category in
                                Text(category.name).tag(Optional(category.name))
                            }
                        }
                        .pickerStyle(.menu)
                    }

                    TextField("ابحث في القنوات", text: $channelSearch)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()

                    if let source = selectedSource,
                       engine.channelsBySource[source.id] == nil {
                        Button {
                            engine.loadChannels(for: source)
                        } label: {
                            if engine.loadingSourceId == source.id {
                                HStack {
                                    ProgressView()
                                    Text("جارٍ تحميل القنوات…")
                                }
                                .frame(maxWidth: .infinity)
                            } else {
                                Label("تحميل قنوات «\(source.name)»", systemImage: "arrow.down.circle")
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .buttonStyle(.bordered)
                        .disabled(engine.loadingSourceId != nil)
                    } else if browsedChannels.isEmpty {
                        Text(sportsOnly
                             ? "لا قنوات رياضية مطابقة؛ قد لا تحمل أسماء قنوات مصدرك علامات رياضية واضحة. أوقف فلتر «القنوات الرياضية» أو ابحث يدوياً."
                             : "لا قنوات مطابقة لبحثك أو تصنيفك.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("\(cachedFilteredChannels.count) قناة مطابقة\(sportsOnly ? " رياضية" : "")")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                        LazyVStack(alignment: .leading, spacing: 8) {
                            ForEach(browsedChannels) { channel in
                                channelRow(channel)
                            }
                        }
                        if cachedFilteredChannels.count > browsedChannels.count {
                            Text("يظهر أول \(browsedChannels.count) من \(cachedFilteredChannels.count) قناة مطابقة؛ ضيّق البحث أو التصنيف للوصول لبقيتها.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                } else {
                    let allSaved = channelTab == 1 ? engine.favoriteChannels : engine.recentChannels
                    let saved = sportsOnly
                        ? allSaved.filter { isSportsChannel(name: $0.name, group: $0.group) }
                        : allSaved
                    if saved.isEmpty {
                        Text(sportsOnly && !allSaved.isEmpty
                             ? "لا قنوات رياضية في هذه القائمة. أوقف فلتر «القنوات الرياضية» لعرض الكل."
                             : (channelTab == 1
                                ? "لا قنوات مفضلة بعد؛ اضغط نجمة أي قناة لإضافتها."
                                : "لا قنوات حديثة بعد؛ اختر قناة وستظهر هنا."))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        LazyVStack(alignment: .leading, spacing: 8) {
                            ForEach(saved) { item in
                                savedChannelRow(item)
                            }
                        }
                    }
                }
            }
        }
        .cardStyle()
    }

    func channelRow(_ channel: SourceChannel) -> some View {
        let isVideo = engine.isSelected(channel, kind: .video)
        let isAudio = engine.isSelected(channel, kind: .audio)
        return HStack(spacing: 8) {
            if isVideo || isAudio {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(channel.name)
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    if let group = channel.group {
                        Text(group)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if isSportsChannel(name: channel.name, group: channel.group) {
                        StatusBadge(title: "رياضية", systemImage: "sportscourt",
                                    color: MoalliqTheme.orange)
                    }
                }
                if isVideo || isAudio {
                    Text(isVideo && isAudio ? "مختارة للصورة والصوت" : (isVideo ? "مختارة للصورة" : "مختارة للصوت"))
                        .font(.caption2.bold())
                        .foregroundStyle(.green)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                engine.toggleFavorite(channel)
            } label: {
                let favorite = engine.isFavorite(channel)
                Image(systemName: favorite ? "star.fill" : "star")
                    .foregroundStyle(favorite ? Color.yellow : Color.secondary)
            }

            Button("صورة") {
                engine.selectChannel(channel, as: .video)
                selectedTab = .player
            }
            .buttonStyle(.bordered)
            .tint(isVideo ? .green : nil)

            Button("صوت") {
                engine.selectChannel(channel, as: .audio)
                selectedTab = .player
            }
            .buttonStyle(.bordered)
            .tint(isAudio ? .green : nil)
        }
    }

    func savedChannelRow(_ item: SavedChannel) -> some View {
        let sourceName = engine.sources.first(where: { $0.id == item.sourceId })?.name ?? ""
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text([item.group, sourceName.isEmpty ? nil : sourceName]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button("صورة") {
                engine.selectSavedChannel(item, as: .video)
                selectedTab = .player
            }
            .buttonStyle(.bordered)

            Button("صوت") {
                engine.selectSavedChannel(item, as: .audio)
                selectedTab = .player
            }
            .buttonStyle(.bordered)
        }
    }

}
