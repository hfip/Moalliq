import SwiftUI

/// صفحة المشغّل في Apple TV: سطح فيديو كبير 16:9 وتحكم كامل
/// بالريموت (تشغيل، مزامنة، إزاحة، صوت، مسارات داخلية، روابط).
/// كل بطاقة بنية مستقلة مغلفة بـ AnyView حتى لا يتسلسل نوع
/// الصفحة في نوع الجذر عند أول تخطيط.
struct TVPlayerView: View {
    @ObservedObject var engine: MatchEngine
    @State private var showFullScreen = false
    @State private var showAudioSwitch = false

    var body: some View {
        TVPageView(
            title: "المشغّل",
            subtitle: "صورة القناة الأجنبية مع صوت التعليق العربي، ومزامنة يدوية أو تلقائية.",
            content: AnyView(content)
        )
        .fullScreenCover(isPresented: $showFullScreen) {
            AnyView(TVFullScreenPlayerView(engine: engine) {
                showFullScreen = false
            })
        }
        .sheet(isPresented: $showAudioSwitch) {
            AnyView(TVAudioSwitchView(engine: engine) {
                showAudioSwitch = false
            })
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 28) {
            AnyView(TVPlayerSurfaceCard(engine: engine,
                                        isFullScreenActive: showFullScreen) {
                showFullScreen = true
            })
            AnyView(TVSelectionSummaryView(engine: engine))
            AnyView(TVPlayerControlsCard(engine: engine) {
                showAudioSwitch = true
            })
            AnyView(TVPlayerOffsetCard(engine: engine))
            AnyView(TVPlayerVolumeCard(engine: engine))
            AnyView(TVPlayerStatusCard(engine: engine))
            AnyView(TVPlayerInternalAudioCard(engine: engine))
            AnyView(TVPlayerDirectLinksCard(engine: engine))
        }
    }
}

// MARK: - سطح الفيديو

/// سطح الفيديو المشترك مع آيفون: آبل أو VLC حسب محرك الصورة،
/// معزول بـ AnyView. عند الشاشة الكاملة يُعطَّل السطح المدمج
/// (isActive) حتى لا تتنافس طبقتان على المشغّل نفسه.
struct TVPlayerVideoSurface: View {
    @ObservedObject var engine: MatchEngine
    var isActive: Bool = true

    var body: some View {
        ZStack {
            Color.black
            surface
            overlay
        }
    }

    private var surface: AnyView {
        if engine.videoEngineKind == .vlc {
            if let vlc = engine.vlcPlayer(for: .video, create: false) {
                return AnyView(VLCVideoSurfaceView(streamPlayer: vlc,
                                                   isActive: isActive))
            }
            return AnyView(Color.black)
        }
        return AnyView(VideoSurfaceView(player: engine.videoPlayer,
                                        isActive: isActive))
    }

    @ViewBuilder
    private var overlay: some View {
        if !engine.hasVideo {
            VStack(spacing: 14) {
                Image(systemName: "tv.slash")
                    .font(.system(size: 64))
                    .foregroundStyle(.secondary)
                Text("لا بث صورة بعد")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                Text("اختر قناة صورة من المباريات أو القنوات، أو ضع رابطاً مباشراً بالأسفل.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(32)
        } else if engine.videoIsAudioOnly {
            VStack(spacing: 14) {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(MoalliqTheme.orange)
                Text("هذا البث صوت فقط، بلا صورة")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                if !engine.videoName.isEmpty {
                    Text(engine.videoName)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(32)
        } else if engine.videoState == .loading {
            VStack(spacing: 16) {
                ProgressView()
                    .controlSize(.large)
                Text("جارٍ تحميل الصورة…")
                    .font(.title3)
                    .foregroundStyle(.white)
                if let attempt = engine.attemptText(for: .video) {
                    Text(attempt)
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(32)
        }
    }
}

struct TVPlayerSurfaceCard: View {
    @ObservedObject var engine: MatchEngine
    let isFullScreenActive: Bool
    let onFullScreen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            AnyView(TVPlayerVideoSurface(engine: engine,
                                         isActive: !isFullScreenActive))
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(MoalliqTheme.cardBorder, lineWidth: 1)
                )

            HStack(spacing: 16) {
                TVChoiceButton(
                    title: engine.isPlaying ? "إيقاف مؤقت" : "تشغيل",
                    systemImage: engine.isPlaying ? "pause.fill" : "play.fill"
                ) {
                    engine.togglePlayPause()
                }
                TVChoiceButton(title: "ملء الشاشة",
                               systemImage: "arrow.up.left.and.arrow.down.right") {
                    onFullScreen()
                }
                Spacer()
                tvpStateBadge(title: "الصورة",
                              name: engine.videoName,
                              state: engine.videoState)
                tvpStateBadge(title: "الصوت",
                              name: engine.useInternalAudio ? "مسار داخلي" : engine.audioName,
                              state: engine.audioState)
            }

            if let message = engine.statusMessage, !message.isEmpty {
                Text(message)
                    .font(.title3)
                    .foregroundStyle(MoalliqTheme.orange)
            }
        }
        .tvCardStyle()
    }
}

/// شارة حالة طرف واحد: الاسم وحالة البث بلونها.
func tvpStateBadge(title: String, name: String, state: StreamState) -> some View {
    HStack(spacing: 8) {
        Circle()
            .fill(tvStateColor(state))
            .frame(width: 14, height: 14)
        Text(name.isEmpty ? "\(title): \(state.title)"
                          : "\(title): \(name) · \(state.title)")
            .font(.headline)
            .foregroundStyle(.white)
            .lineLimit(1)
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .background(Color.white.opacity(0.07), in: Capsule())
}

// MARK: - الشاشة الكاملة

/// شاشة كاملة بسطح كامل وتحكم ريموت: تشغيل/إيقاف، تبديل صوت،
/// مزامنة ± ثانية، وإغلاق. تبديل الصوت يفتح ورقة التبديل فوقها.
struct TVFullScreenPlayerView: View {
    @ObservedObject var engine: MatchEngine
    let onClose: () -> Void
    @State private var showAudioSwitch = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            AnyView(TVPlayerVideoSurface(engine: engine))
                .ignoresSafeArea()

            VStack {
                HStack(spacing: 16) {
                    tvpStateBadge(title: "الصورة",
                                  name: engine.videoName,
                                  state: engine.videoState)
                    tvpStateBadge(title: "الصوت",
                                  name: engine.useInternalAudio ? "مسار داخلي" : engine.audioName,
                                  state: engine.audioState)
                    Spacer()
                    Text(tvpOffsetText(engine.targetOffset))
                        .font(.headline.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.black.opacity(0.55), in: Capsule())
                }
                Spacer()
                controls
            }
            .padding(48)
        }
        .sheet(isPresented: $showAudioSwitch) {
            AnyView(TVAudioSwitchView(engine: engine) {
                showAudioSwitch = false
            })
        }
        .onPlayPauseCommand {
            engine.togglePlayPause()
        }
        .onExitCommand {
            onClose()
        }
    }

    private var controls: some View {
        HStack(spacing: 18) {
            TVChoiceButton(
                title: engine.isPlaying ? "إيقاف" : "تشغيل",
                systemImage: engine.isPlaying ? "pause.fill" : "play.fill"
            ) {
                engine.togglePlayPause()
            }
            TVChoiceButton(title: "تبديل الصوت",
                           systemImage: "speaker.wave.2.fill") {
                showAudioSwitch = true
            }
            TVChoiceButton(title: "الصوت أبكر 1ث",
                           systemImage: "gobackward") {
                engine.adjustOffset(by: -1)
            }
            TVChoiceButton(title: "الصوت أأخر 1ث",
                           systemImage: "goforward") {
                engine.adjustOffset(by: 1)
            }
            TVChoiceButton(title: "مزامنة من المباشر",
                           systemImage: "dot.radiowaves.left.and.right") {
                engine.syncFromLive()
            }
            Spacer()
            TVChoiceButton(title: "إغلاق", systemImage: "xmark") {
                onClose()
            }
        }
        .padding(20)
        .background(Color.black.opacity(0.55),
                    in: RoundedRectangle(cornerRadius: 20))
    }
}

// MARK: - التحكم الأساسي

struct TVPlayerControlsCard: View {
    @ObservedObject var engine: MatchEngine
    let onSwitchAudio: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            TVCardTitle(title: "التحكم", systemImage: "play.rectangle.fill")

            HStack(spacing: 18) {
                TVChoiceButton(
                    title: engine.isPlaying ? "إيقاف مؤقت" : "تشغيل",
                    systemImage: engine.isPlaying ? "pause.fill" : "play.fill"
                ) {
                    engine.togglePlayPause()
                }
                TVChoiceButton(title: "مزامنة من المباشر",
                               systemImage: "dot.radiowaves.left.and.right") {
                    engine.syncFromLive()
                }
                TVChoiceButton(
                    title: engine.isAutoSyncing ? "جارٍ المزامنة التلقائية…" : "مزامنة تلقائية",
                    systemImage: "wand.and.stars",
                    isSelected: engine.isAutoSyncing
                ) {
                    if !engine.isAutoSyncing {
                        engine.autoSync()
                    }
                }
                TVChoiceButton(title: "تبديل الصوت",
                               systemImage: "arrow.triangle.2.circlepath") {
                    onSwitchAudio()
                }
            }

            if engine.isAutoSyncing {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("يُقاس فرق التوقيت بين الصورة والتعليق من البثين…")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            }
            if let message = engine.autoSyncMessage, !message.isEmpty {
                Text(message)
                    .font(.title3)
                    .foregroundStyle(MoalliqTheme.orange)
            }
            if !engine.hasAnyStream {
                Text("لا بث محمّلاً بعد. اختر صورة وصوتاً من المباريات أو القنوات أولاً.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
        }
        .tvCardStyle()
    }
}

// MARK: - ضبط الإزاحة اليدوي

struct TVPlayerOffsetCard: View {
    @ObservedObject var engine: MatchEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            TVCardTitle(title: "ضبط المزامنة يدوياً", systemImage: "timer")

            Text(tvpOffsetText(engine.targetOffset))
                .font(.largeTitle.bold())
                .foregroundStyle(.white)
            Text("الإزاحة الحالية: \(tvpSignedSeconds(engine.targetOffset)) ثانية (من ‎-120‎ إلى ‎+120‎) — مصدرها: \(engine.offsetSource.title)")
                .font(.title3)
                .foregroundStyle(.secondary)

            if let remaining = engine.waitRemaining {
                HStack(spacing: 12) {
                    ProgressView()
                    Text(engine.waitDescription
                         ?? "جارٍ الانتظار \(max(Int(remaining.rounded()), 0)) ثانية لإتمام المزامنة…")
                        .font(.title3.bold())
                        .foregroundStyle(MoalliqTheme.orange)
                }
            }

            HStack(spacing: 16) {
                TVChoiceButton(title: "-10 ث", systemImage: "gobackward.10") {
                    engine.adjustOffset(by: -10)
                }
                TVChoiceButton(title: "-1 ث", systemImage: "gobackward") {
                    engine.adjustOffset(by: -1)
                }
                TVChoiceButton(title: "تصفير", systemImage: "arrow.counterclockwise") {
                    engine.setOffset(0)
                }
                TVChoiceButton(title: "+1 ث", systemImage: "goforward") {
                    engine.adjustOffset(by: 1)
                }
                TVChoiceButton(title: "+10 ث", systemImage: "goforward.10") {
                    engine.adjustOffset(by: 10)
                }
            }

            Text("الموجب يعني أن التعليق متأخر عن الصورة فيُقدَّم، والسالب يعني أنه متقدم عليها فيُؤخَّر. التطبيق يوقف الطرف المتقدم مدة الفرق ثم يكمل.")
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .tvCardStyle()
    }
}

func tvpSignedSeconds(_ seconds: Double) -> String {
    let value = Int(min(max(seconds.rounded(), -120), 120))
    return value > 0 ? "+\(value)" : "\(value)"
}

func tvpOffsetText(_ seconds: Double) -> String {
    let value = Int(min(max(seconds.rounded(), -120), 120))
    if value == 0 { return "الصوت والصورة متطابقان" }
    if value > 0 { return "صوت التعليق متأخر عن الصورة \(value) ثانية" }
    return "صوت التعليق متقدم على الصورة \(-value) ثانية"
}

// MARK: - مستويات الصوت

struct TVPlayerVolumeCard: View {
    @ObservedObject var engine: MatchEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            TVCardTitle(title: "مستويات الصوت", systemImage: "speaker.wave.3.fill")

            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("الصوت الأصلي لقناة الصورة")
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                    Text(engine.isOriginalMuted
                         ? "مكتوم"
                         : "المستوى \(tvpPercent(engine.originalVolume))٪")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                TVChoiceButton(
                    title: engine.isOriginalMuted ? "إلغاء الكتم" : "كتم",
                    systemImage: engine.isOriginalMuted
                        ? "speaker.wave.2.fill" : "speaker.slash.fill",
                    isSelected: engine.isOriginalMuted
                ) {
                    engine.setOriginalMuted(!engine.isOriginalMuted)
                }
                TVChoiceButton(title: "أخفض", systemImage: "minus") {
                    engine.setOriginalVolume(engine.originalVolume - 0.1)
                }
                TVChoiceButton(title: "أعلى", systemImage: "plus") {
                    engine.setOriginalVolume(engine.originalVolume + 0.1)
                }
            }

            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("صوت التعليق العربي")
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                    Text("المستوى \(tvpPercent(engine.commentaryVolume))٪")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                TVChoiceButton(title: "أخفض", systemImage: "minus") {
                    engine.commentaryVolume = min(max(engine.commentaryVolume - 0.1, 0), 1)
                }
                TVChoiceButton(title: "أعلى", systemImage: "plus") {
                    engine.commentaryVolume = min(max(engine.commentaryVolume + 0.1, 0), 1)
                }
            }
        }
        .tvCardStyle()
    }
}

func tvpPercent(_ value: Double) -> Int {
    Int((min(max(value, 0), 1) * 100).rounded())
}

// MARK: - حالة الاتصال وإعادة المحاولة

struct TVPlayerStatusCard: View {
    @ObservedObject var engine: MatchEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            TVCardTitle(title: "حالة الاتصال", systemImage: "antenna.radiowaves.left.and.right")

            Text(engine.connectionStatusText)
                .font(.title3.bold())
                .foregroundStyle(.white)
            Text(engine.connectionStatusDetail)
                .font(.headline)
                .foregroundStyle(.secondary)

            AnyView(tvpStreamStatusRow(engine: engine, kind: .video,
                                       title: "الصورة",
                                       name: engine.videoName,
                                       state: engine.videoState,
                                       engineKind: engine.videoEngineKind))
            AnyView(tvpStreamStatusRow(engine: engine, kind: .audio,
                                       title: "الصوت",
                                       name: engine.useInternalAudio ? "مسار داخلي" : engine.audioName,
                                       state: engine.audioState,
                                       engineKind: engine.audioEngineKind))
        }
        .tvCardStyle()
    }
}

@MainActor
func tvpStreamStatusRow(engine: MatchEngine, kind: StreamKind, title: String,
                        name: String, state: StreamState,
                        engineKind: PlaybackEngineKind) -> some View {
    HStack(spacing: 16) {
        Circle()
            .fill(tvStateColor(state))
            .frame(width: 16, height: 16)
        VStack(alignment: .leading, spacing: 4) {
            Text(name.isEmpty ? "\(title) · \(state.title)"
                              : "\(title): \(name) · \(state.title)")
                .font(.title3)
                .foregroundStyle(.white)
                .lineLimit(1)
            Text("المحرك: \(engineKind.title)"
                 + (engine.attemptText(for: kind).map { " · \($0)" } ?? ""))
                .font(.headline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if case .failed(let reason) = state, !reason.isEmpty {
                Text(reason)
                    .font(.headline)
                    .foregroundStyle(.red)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        if engine.canRetry(kind: kind) {
            TVChoiceButton(title: "إعادة محاولة \(title)",
                           systemImage: "arrow.clockwise") {
                engine.retryStream(kind: kind)
            }
        }
    }
    .padding(18)
    .background(Color.white.opacity(0.05),
                in: RoundedRectangle(cornerRadius: 16))
}

// MARK: - مسارات الصوت الداخلية

struct TVPlayerInternalAudioCard: View {
    @ObservedObject var engine: MatchEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            TVCardTitle(title: "مسارات الصوت داخل قناة الصورة",
                        systemImage: "waveform")

            if engine.internalAudioTracks.isEmpty {
                Text("لا مسارات صوت داخلية مكتشفة في قناة الصورة الحالية. تظهر هنا إن حمل البث أكثر من مسار صوت (مثل تعليق عربي داخل القناة نفسها)، فيكفي اتصال واحد.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            } else {
                HStack(spacing: 16) {
                    TVChoiceButton(title: "استخدام صوت داخلي",
                                   systemImage: "checkmark.circle.fill",
                                   isSelected: engine.useInternalAudio) {
                        engine.enableInternalAudio()
                    }
                    TVChoiceButton(title: "صوت خارجي منفصل",
                                   systemImage: "speaker.wave.2",
                                   isSelected: !engine.useInternalAudio) {
                        engine.disableInternalAudio()
                    }
                }

                ForEach(engine.internalAudioTracks) { track in
                    HStack(spacing: 16) {
                        TVChoiceButton(
                            title: track.displayName,
                            systemImage: "waveform",
                            isSelected: engine.useInternalAudio
                                && engine.selectedInternalAudioTrackId == track.id
                        ) {
                            engine.selectInternalAudioTrack(track.id)
                        }
                        if track.isArabic {
                            Text("عربي")
                                .font(.headline.bold())
                                .foregroundStyle(.green)
                        }
                        Spacer()
                    }
                }
            }
        }
        .tvCardStyle()
    }
}

// MARK: - الروابط المباشرة وآخر الروابط

struct TVPlayerDirectLinksCard: View {
    @ObservedObject var engine: MatchEngine
    @State private var videoLink = ""
    @State private var audioLink = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            TVCardTitle(title: "روابط مباشرة", systemImage: "link")

            AnyView(linkRow(title: "رابط صورة مباشر",
                            placeholder: "https://…",
                            text: $videoLink,
                            kind: .video))
            AnyView(recentsList(title: "آخر روابط الصورة",
                                links: engine.recentVideoLinks,
                                kind: .video))

            Divider()

            AnyView(linkRow(title: "رابط صوت تعليق مباشر",
                            placeholder: "https://…",
                            text: $audioLink,
                            kind: .audio))
            AnyView(recentsList(title: "آخر روابط الصوت",
                                links: engine.recentAudioLinks,
                                kind: .audio))
        }
        .tvCardStyle()
    }

    private func linkRow(title: String, placeholder: String,
                         text: Binding<String>, kind: StreamKind) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.title3.bold())
                .foregroundStyle(.white)
            HStack(spacing: 16) {
                TextField(placeholder, text: text)
                    .font(.title3)
                    .autocorrectionDisabled()
                    .environment(\.layoutDirection, .leftToRight)
                TVChoiceButton(title: kind == .video ? "تشغيل الصورة" : "تشغيل الصوت",
                               systemImage: "play.fill") {
                    if engine.load(kind: kind, urlString: text.wrappedValue,
                                   autoplay: true) {
                        text.wrappedValue = ""
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func recentsList(title: String, links: [String],
                             kind: StreamKind) -> some View {
        if links.isEmpty {
            Text("\(title): لا شيء محفوظاً بعد.")
                .font(.headline)
                .foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(.headline.bold())
                    .foregroundStyle(.secondary)
                ForEach(links, id: \.self) { link in
                    HStack(spacing: 16) {
                        TVChoiceButton(title: tvpLinkTitle(link),
                                       systemImage: "clock.arrow.circlepath") {
                            _ = engine.load(kind: kind, urlString: link,
                                            autoplay: true)
                        }
                        TVChoiceButton(title: "حذف", systemImage: "trash") {
                            engine.deleteRecent(link: link, kind: kind)
                        }
                        Spacer()
                    }
                }
            }
        }
    }
}

/// عنوان قصير مقروء لرابط محفوظ، دون عرض الرابط الكامل على الشاشة.
func tvpLinkTitle(_ link: String) -> String {
    guard let url = URL(string: link) else { return "رابط محفوظ" }
    let name = url.lastPathComponent.removingPercentEncoding ?? url.lastPathComponent
    if !name.isEmpty, name != "/" {
        return name
    }
    return url.host ?? "رابط محفوظ"
}
