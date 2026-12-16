import SwiftUI

extension ContentView {
    var selectedSource: IPTVSource? {
        if let selectedSourceId,
           let source = engine.sources.first(where: { $0.id == selectedSourceId }) {
            return source
        }
        return engine.sources.first
    }

    /// عدد القنوات الرياضية المستخرجة من أسماء قنوات المصدر وتصنيفاتها.
    var sportsChannelCount: Int {
        guard let source = selectedSource,
              let channels = engine.channelsBySource[source.id] else { return 0 }
        return channels.filter { isSportsChannel(name: $0.name, group: $0.group) }.count
    }

    var filteredChannels: [SourceChannel] {
        guard let source = selectedSource else { return [] }
        var all = engine.channelsBySource[source.id] ?? []
        if sportsOnly {
            all = all.filter { isSportsChannel(name: $0.name, group: $0.group) }
        }
        if let categoryFilter {
            all = all.filter { $0.group == categoryFilter }
        }
        let query = channelSearch.trimmingCharacters(in: .whitespaces)
        if !query.isEmpty {
            all = all.filter {
                $0.name.localizedCaseInsensitiveContains(query)
                    || ($0.group?.localizedCaseInsensitiveContains(query) ?? false)
            }
        }
        return all
    }

    var browsedChannels: [SourceChannel] {
        Array(filteredChannels.prefix(200))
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
                        Text(source.name).tag(Optional(source.id))
                    }
                }
                .pickerStyle(.menu)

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
                        Text("\(sportsChannelCount) قناة")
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
                        Text("\(filteredChannels.count) قناة مطابقة\(sportsOnly ? " رياضية" : "")")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                        ForEach(browsedChannels) { channel in
                            channelRow(channel)
                        }
                        if filteredChannels.count > browsedChannels.count {
                            Text("يظهر أول \(browsedChannels.count) من \(filteredChannels.count) قناة مطابقة؛ ضيّق البحث أو التصنيف للوصول لبقيتها.")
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
                        ForEach(saved) { item in
                            savedChannelRow(item)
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
                Image(systemName: engine.isFavorite(channel) ? "star.fill" : "star")
                    .foregroundStyle(engine.isFavorite(channel) ? Color.yellow : Color.secondary)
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
