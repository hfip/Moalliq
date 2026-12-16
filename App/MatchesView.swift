import SwiftUI
import UIKit

extension ContentView {
    /// مباريات معروضة بعد الفلتر والبحث: افتراضياً جارية وقادمة اليوم
    /// دون المنتهية، حتى لا يغرق المستخدم في دليل ضخم دفعة واحدة.
    /// مفتاح مدخلات الدليل: تغيّره وحده يعيد فلترة المباريات خارج الرسم.
    var matchCacheInputKey: String {
        [String(engine.matchesRevision), matchFilter.rawValue, matchSearch,
         engine.showAllProgrammes ? "1" : "0",
         String(Int(Date().timeIntervalSince1970 / 60))].joined(separator: "|")
    }

    func refreshMatchCache() {
        cachedFilteredMatches = computeFilteredMatches()
    }

    private func computeFilteredMatches() -> [MatchEvent] {
        let now = Date()
        let calendar = Calendar.current
        let endOfToday = calendar.date(byAdding: .day, value: 1,
                                       to: calendar.startOfDay(for: now)) ?? now
        var result = engine.visibleMatches.filter { match in
            switch matchFilter {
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
        let query = matchSearch.trimmingCharacters(in: .whitespaces)
        if !query.isEmpty {
            result = result.filter { match in
                match.title.localizedCaseInsensitiveContains(query)
                    || match.entries.contains {
                        $0.channel.name.localizedCaseInsensitiveContains(query)
                    }
            }
        }
        return result
    }

    var matchesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("مباريات اليوم")

            if engine.xtreamSources.isEmpty {
                Text("أضف اشتراك IPTV (Xtream) في بطاقة «مصادر القنوات» أولاً؛ مباريات اليوم تُبنى من دليل برامج اشتراكك، والقنوات الناقلة لكل مباراة تظهر بأرقامها ولغاتها.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button {
                    selectedTab = .settings
                } label: {
                    Label("إضافة اشتراك من الإعدادات", systemImage: "gearshape")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            } else {
                Picker("مصدر الدليل", selection: Binding(
                    get: { engine.matchesSourceId ?? engine.xtreamSources.first?.id },
                    set: { engine.setMatchesSourceId($0) }
                )) {
                    ForEach(engine.xtreamSources) { source in
                        Text(engine.sourceRoleText(source).map { "\(source.name) — \($0)" }
                             ?? source.name)
                            .tag(Optional(source.id))
                    }
                }
                .pickerStyle(.menu)

                Button {
                    if let source = engine.xtreamSources.first(where: { $0.id == engine.matchesSourceId })
                        ?? engine.xtreamSources.first {
                        matchVisibleLimit = 20
                        engine.loadMatches(source: source)
                    }
                } label: {
                    if engine.isLoadingMatches {
                        HStack {
                            ProgressView()
                            Text("جارٍ تحميل دليل اليوم وتجميع المباريات…")
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        Label(engine.matches.isEmpty ? "تحميل مباريات اليوم" : "تحديث مباريات اليوم",
                              systemImage: "calendar.badge.clock")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(engine.isLoadingMatches)

                if let message = engine.matchesMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if !engine.matches.isEmpty {
                    Picker("فلتر المباريات", selection: $matchFilter) {
                        ForEach(MatchFilter.allCases) { filter in
                            Text(filter.title).tag(filter)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: matchFilter) { _, _ in matchVisibleLimit = 20 }

                    TextField("ابحث عن مباراة أو قناة ناقلة", text: $matchSearch)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        .onChange(of: matchSearch) { _, _ in matchVisibleLimit = 20 }

                    HStack(spacing: 8) {
                        Text("\(cachedFilteredMatches.count) مباراة")
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                        Text(matchFilter == .all
                             ? "كل الدليل بما فيه المنتهية"
                             : "الجارية أولاً ثم الأقرب، والمنتهية مخفية")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if engine.showAllProgrammes {
                            StatusBadge(title: "كل البرامج", systemImage: "list.bullet",
                                        color: MoalliqTheme.orange)
                        }
                    }

                    if cachedFilteredMatches.isEmpty {
                        Text(engine.visibleMatches.isEmpty
                             ? "لا أحداث رياضية مرجحة في دليل اليوم. فعّل «إظهار كل برامج اليوم» من الإعدادات، أو ابحث يدوياً في تبويب القنوات."
                             : "لا مباريات مطابقة لفلترك أو بحثك. جرّب «اليوم» أو «الكل».")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(cachedFilteredMatches.prefix(matchVisibleLimit))) { match in
                        Button {
                            engine.openMatch(match)
                            matchAddSearch = ""
                            matchPasteLink = ""
                            showMatchDetail = true
                        } label: {
                            matchRow(match)
                        }
                    }
                    }

                    if cachedFilteredMatches.count > matchVisibleLimit {
                        Button {
                            matchVisibleLimit += 20
                        } label: {
                            Label("عرض المزيد (يظهر \(min(matchVisibleLimit, cachedFilteredMatches.count)) من \(cachedFilteredMatches.count))",
                                  systemImage: "chevron.down.circle")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
        .cardStyle()
    }

    func matchRow(_ match: MatchEvent) -> some View {
        HStack(spacing: 10) {
            Image(systemName: match.isLive() ? "dot.radiowaves.left.and.right" : "sportscourt")
                .foregroundStyle(match.isLive() ? Color.red : Color.secondary)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(match.title)
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .multilineTextAlignment(.leading)
                    if match.isLive() {
                        StatusBadge(title: "مباشر", systemImage: "dot.radiowaves.left.and.right",
                                    color: .red)
                    }
                }
                Text("\(matchStatusText(match)) · \(match.entries.count) قناة\(match.languagesSummary.isEmpty ? "" : " · \(match.languagesSummary)")")
                    .font(.caption2)
                    .foregroundStyle(match.isLive() ? Color.red : Color.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.left")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }

    /// شاشة مباراة: القنوات الناقلة بأرقامها ولغاتها واختيار الصورة والصوت.
    var matchDetailSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let match = engine.currentMatch {
                        Text(match.title)
                            .font(.title3.bold())
                            .foregroundStyle(.white)
                        Text(matchStatusText(match))
                            .font(.subheadline)
                            .foregroundStyle(match.isLive() ? Color.red : Color.secondary)
                        Text("اختر قناة الصورة بزر «صورة» وقناة التعليق بزر «صوت». الرقم هو رقم القناة في اشتراكها، واللغة تخمين من اسم القناة وتصنيفها لا يقين. إن كان اشتراك الصورة حدّه بث واحد، خذ الصوت من اشتراكك الثاني بالزر بالأسفل.")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        selectionSummary

                        if let audioSource = engine.defaultAudioSource,
                           audioSource.id != engine.defaultVideoSource?.id {
                            Button {
                                selectedSourceId = audioSource.id
                                categoryFilter = nil
                                sportsOnly = true
                                if engine.channelsBySource[audioSource.id] == nil {
                                    engine.loadChannels(for: audioSource)
                                }
                                showMatchDetail = false
                                selectedTab = .channels
                            } label: {
                                Label("اختيار الصوت من اشتراك الصوت «\(audioSource.name)»",
                                      systemImage: "speaker.wave.2")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                        }

                        ForEach(match.entries) { entry in
                            matchEntryRow(entry, removable: true)
                        }
                        if match.entries.isEmpty {
                            Text("لا قنوات ناقلة مربوطة بهذه المباراة الآن. أضف قناة يدوياً بالبحث بالأسفل.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }

                        Divider().overlay(Color.white.opacity(0.12))

                        Text("لصق رابط صوت مباشر")
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                        HStack {
                            TextField("رابط صوت التعليق", text: $matchPasteLink)
                                .textFieldStyle(.roundedBorder)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                                .environment(\.layoutDirection, .leftToRight)
                            Button("الصق") {
                                if let text = UIPasteboard.general.string {
                                    matchPasteLink = text.trimmingCharacters(in: .whitespacesAndNewlines)
                                }
                            }
                            .buttonStyle(.bordered)
                            Button("تشغيل الصوت") {
                                if engine.switchAudio(toDirectLink: matchPasteLink) {
                                    showMatchDetail = false
                                }
                            }
                            .buttonStyle(.borderedProminent)
                        }

                        Divider().overlay(Color.white.opacity(0.12))

                        Text("إضافة قناة يدوياً لتصحيح التجميع")
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                        TextField("ابحث في قنوات المصدر", text: $matchAddSearch)
                            .textFieldStyle(.roundedBorder)
                            .autocorrectionDisabled()
                        ForEach(matchAddCandidates) { channel in
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(channel.name)
                                        .font(.subheadline)
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text([channel.numberLabel, channel.group]
                                        .compactMap { $0 }.joined(separator: " · "))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                Button("إضافة") {
                                    engine.addChannelToCurrentMatch(channel)
                                }
                                .buttonStyle(.bordered)
                            }
                        }

                        Button {
                            if engine.saveMergedChannel(name: match.title,
                                                        videoURL: videoURLText,
                                                        audioURL: audioURLText,
                                                        videoDelayMs: engine.videoDelayMs,
                                                        audioDelayMs: engine.audioDelayMs) {
                                showMatchDetail = false
                            }
                        } label: {
                            Label("حفظ كقناة مدمجة باسم المباراة", systemImage: "bookmark")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        Text("لم تُفتح مباراة بعد.")
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(16)
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("القنوات الناقلة")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("إغلاق") { showMatchDetail = false }
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .preferredColorScheme(.dark)
    }

    var matchAddCandidates: [SourceChannel] {
        guard let sourceId = engine.matchesSourceId ?? engine.xtreamSources.first?.id,
              let channels = engine.channelsBySource[sourceId] else { return [] }
        let query = matchAddSearch.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return [] }
        let existing = Set(engine.currentMatch?.entries.map { $0.channel.id } ?? [])
        return Array(channels.filter {
            !existing.contains($0.id)
                && ($0.name.localizedCaseInsensitiveContains(query)
                    || ($0.group?.localizedCaseInsensitiveContains(query) ?? false))
        }.prefix(30))
    }

    func matchEntryRow(_ entry: MatchChannelEntry, removable: Bool) -> some View {
        let channel = entry.channel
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
                Text([channel.numberLabel, entry.languageGuess, channel.group,
                      engine.sourceName(forSourceId: channel.sourceId),
                      entry.addedManually ? "مضافة يدوياً" : nil]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if isVideo || isAudio {
                    Text(isVideo && isAudio ? "مختارة للصورة والصوت" : (isVideo ? "مختارة للصورة" : "مختارة للصوت"))
                        .font(.caption2.bold())
                        .foregroundStyle(.green)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button("صورة") {
                engine.selectChannel(channel, as: .video)
                showMatchDetail = false
                selectedTab = .player
            }
            .buttonStyle(.bordered)
            .tint(isVideo ? .green : nil)

            Button("صوت") {
                engine.switchAudio(to: channel)
                showMatchDetail = false
                selectedTab = .player
            }
            .buttonStyle(.bordered)
            .tint(isAudio ? .green : nil)

            if removable {
                Button(role: .destructive) {
                    engine.removeEntryFromCurrentMatch(entry)
                } label: {
                    Image(systemName: "minus.circle")
                }
            }
        }
        .padding(8)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
    }

    /// لوحة تبديل الصوت أثناء المشاهدة دون قطع الصورة.
}
