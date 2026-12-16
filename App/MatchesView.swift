import SwiftUI
import UIKit

extension ContentView {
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
                        Text(source.name).tag(Optional(source.id))
                    }
                }
                .pickerStyle(.menu)

                Button {
                    if let source = engine.xtreamSources.first(where: { $0.id == engine.matchesSourceId })
                        ?? engine.xtreamSources.first {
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

                Toggle("إظهار كل برامج اليوم، لا الرياضية فقط", isOn: $engine.showAllProgrammes)
                    .font(.subheadline)
                    .foregroundStyle(.white)

                if let message = engine.matchesMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if !engine.matches.isEmpty, engine.visibleMatches.isEmpty {
                    Text("لا أحداث رياضية مرجحة في دليل اليوم. فعّل «إظهار كل برامج اليوم» أو ابحث يدوياً في القنوات بالأسفل.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                ForEach(Array(engine.visibleMatches.prefix(50))) { match in
                    Button {
                        engine.openMatch(match)
                        matchAddSearch = ""
                        matchPasteLink = ""
                        showMatchDetail = true
                    } label: {
                        matchRow(match)
                    }
                }
                if engine.visibleMatches.count > 50 {
                    Text("يظهر أول 50 حدثاً؛ الجارية الآن أولاً ثم الأقرب بدءاً.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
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
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if match.isLive() {
                        StatusBadge(title: "مباشر", systemImage: "dot.radiowaves.left.and.right",
                                    color: .red)
                    }
                }
                Text("\(matchStatusText(match)) · \(match.entries.count) قناة ناقلة")
                    .font(.caption2)
                    .foregroundStyle(match.isLive() ? Color.red : Color.secondary)
                if !match.languagesSummary.isEmpty {
                    Text("الأصوات: \(match.languagesSummary) (تخمين من أسماء القنوات)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.left")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(10)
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
                        Text("اختر قناة الصورة بزر «صورة» وقناة التعليق بزر «صوت». الرقم هو رقم القناة في اشتراكك، واللغة تخمين من اسم القناة وتصنيفها لا يقين.")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        selectionSummary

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
