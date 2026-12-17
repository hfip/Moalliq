import SwiftUI

/// مكوّنات واجهة Apple TV المشتركة: بطاقات كبيرة وتركيز ريموت
/// واضح بأسلوب النظام (.card) وخطوط مقروءة من مسافة المشاهدة.
/// كل بنية مستقلة وحدود AnyView عند التجميع في الجذر، حتى لا
/// يتكرر فيضان عمق نوع SwiftUI الذي كشفه تقرير كراش 3.2.2.
extension View {
    func tvCardStyle() -> some View {
        self
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MoalliqTheme.cardFill,
                        in: RoundedRectangle(cornerRadius: 24))
            .overlay(
                RoundedRectangle(cornerRadius: 24)
                    .stroke(MoalliqTheme.cardBorder, lineWidth: 1)
            )
    }
}

struct TVSectionTitle: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.largeTitle.bold())
                .foregroundStyle(.white)
            if let subtitle {
                Text(subtitle)
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            Rectangle()
                .fill(MoalliqTheme.accentGradient)
                .frame(width: 72, height: 5)
                .clipShape(Capsule())
                .padding(.top, 4)
        }
    }
}

struct TVCardTitle: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.title2.bold())
            .foregroundStyle(.white)
    }
}

/// زر اختيار واضح للريموت: تركيز النظام يكبّره ويضيئه،
/// والمختار مبرز بالتدرج وعلامة صح.
struct TVChoiceButton: View {
    let title: String
    var systemImage: String?
    var isSelected: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                } else if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(MoalliqTheme.accentGradient)
                } else {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color.white.opacity(0.08))
                }
            }
        }
        .buttonStyle(.card)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

/// خانة محرك واحدة بخيارين كبيرين، كما طلب المستخدم في آيفون:
/// «محرك الصورة» آبل/VLC و«محرك الصوت» آبل/VLC.
struct TVEngineChoiceBoxView: View {
    let title: String
    let systemImage: String
    let selected: PlaybackEngineKind
    let onSelect: (PlaybackEngineKind) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(title, systemImage: systemImage)
                .font(.title3.bold())
                .foregroundStyle(.white)
            HStack(spacing: 18) {
                ForEach(PlaybackEngineKind.allCases) { kind in
                    AnyView(TVChoiceButton(
                        title: kind.title,
                        systemImage: kind == .apple ? "apple.logo" : "play.tv.fill",
                        isSelected: kind == selected
                    ) {
                        onSelect(kind)
                    })
                }
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05),
                    in: RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
    }
}

/// ملخص اختياري الصورة والصوت ومصدر كل منهما.
struct TVSelectionSummaryView: View {
    @ObservedObject var engine: MatchEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: engine.selectedVideoRef == nil
                      ? "tv" : "checkmark.circle.fill")
                    .foregroundStyle(engine.selectedVideoRef == nil
                                     ? Color.secondary : Color.green)
                Text("الصورة: \(engine.selectedVideoRef?.channelName ?? (engine.videoName.isEmpty ? "لم تُختر بعد" : engine.videoName)) — من \(engine.selectionSourceName(kind: .video))")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            HStack(spacing: 10) {
                Image(systemName: engine.selectedAudioRef == nil
                      ? "speaker.wave.2" : "checkmark.circle.fill")
                    .foregroundStyle(engine.selectedAudioRef == nil
                                     ? Color.secondary : Color.green)
                Text(engine.useInternalAudio
                     ? "الصوت: مسار داخلي في قناة الفيديو (اتصال واحد)"
                     : "الصوت: \(engine.selectedAudioRef?.channelName ?? (engine.audioName.isEmpty ? "لم تُختر بعد" : engine.audioName)) — من \(engine.selectionSourceName(kind: .audio))")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            if engine.selectionsFromDifferentSources {
                Text("اشتراكان مختلفان: اتصال واحد في كل اشتراك، بلا تحذير.")
                    .font(.headline.bold())
                    .foregroundStyle(.green)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.06),
                    in: RoundedRectangle(cornerRadius: 18))
    }
}

/// صف قناة تلفزيوني: الاسم والرقم والتصنيف وزرا صورة/صوت ومفضلة،
/// كلها قابلة للتركيز بالريموت.
struct TVChannelRowView: View {
    @ObservedObject var engine: MatchEngine
    let channel: SourceChannel
    let onPickVideo: () -> Void
    let onPickAudio: () -> Void

    var body: some View {
        let isVideo = engine.isSelected(channel, kind: .video)
        let isAudio = engine.isSelected(channel, kind: .audio)
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    if isVideo || isAudio {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                    Text(channel.name)
                        .font(.title3)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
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
                        StatusBadge(title: "رياضية", systemImage: "sportscourt",
                                    color: MoalliqTheme.orange)
                    }
                    if isVideo || isAudio {
                        Text(isVideo && isAudio
                             ? "مختارة للصورة والصوت"
                             : (isVideo ? "مختارة للصورة" : "مختارة للصوت"))
                            .font(.headline.bold())
                            .foregroundStyle(.green)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                engine.toggleFavorite(channel)
            } label: {
                let favorite = engine.isFavorite(channel)
                Image(systemName: favorite ? "star.fill" : "star")
                    .font(.title3)
                    .foregroundStyle(favorite ? Color.yellow : Color.secondary)
                    .padding(12)
            }
            .buttonStyle(.card)
            .accessibilityLabel(engine.isFavorite(channel)
                                ? "إزالة من المفضلة" : "إضافة للمفضلة")

            TVChoiceButton(title: "صورة", systemImage: "tv",
                           isSelected: isVideo, action: onPickVideo)
            TVChoiceButton(title: "صوت", systemImage: "speaker.wave.2.fill",
                           isSelected: isAudio, action: onPickAudio)
        }
        .padding(.vertical, 8)
    }
}

struct TVSavedChannelRowView: View {
    @ObservedObject var engine: MatchEngine
    let item: SavedChannel
    let onPickVideo: () -> Void
    let onPickAudio: () -> Void

    var body: some View {
        let sourceName = engine.sources
            .first(where: { $0.id == item.sourceId })?.name ?? ""
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name)
                    .font(.title3)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text([item.group, sourceName.isEmpty ? nil : sourceName]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            TVChoiceButton(title: "صورة", systemImage: "tv", action: onPickVideo)
            TVChoiceButton(title: "صوت", systemImage: "speaker.wave.2.fill",
                           action: onPickAudio)
        }
        .padding(.vertical, 8)
    }
}

func tvMatchStatusText(_ match: MatchEvent) -> String {
    let now = Date()
    let formatter = DateFormatter()
    formatter.dateFormat = "HH:mm"
    formatter.locale = Locale(identifier: "ar")
    if match.isLive(now: now) {
        return "جارية الآن · بدأت \(formatter.string(from: match.start))"
    }
    if match.start > now {
        let minutes = Int(match.start.timeIntervalSince(now) / 60)
        if minutes < 60 {
            return "تبدأ بعد \(max(minutes, 1)) دقيقة · \(formatter.string(from: match.start))"
        }
        return "تبدأ \(formatter.string(from: match.start)) · بعد \(minutes / 60) ساعة و\(minutes % 60) دقيقة"
    }
    return "انتهت · \(formatter.string(from: match.start))"
}

func tvStateColor(_ state: StreamState) -> Color {
    switch state {
    case .idle: return .secondary
    case .loading: return .orange
    case .ready: return .green
    case .failed: return .red
    }
}
