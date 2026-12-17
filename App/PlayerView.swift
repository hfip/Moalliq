import AVKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers


/// سطح الصورة المدمج بنية مستقلة: شرط VLC/آبل معزول هنا، وكل
/// فرع AnyView، فلا يتسلسل نوعا السطحين في نوع بطاقة المشغّل.
struct VideoSurfaceContainerView: View {
    @ObservedObject var engine: MatchEngine
    @Binding var isFullScreenPresented: Bool
    @ObservedObject var pictureInPicture: PictureInPictureManager

    var body: some View {
        surface
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var surface: AnyView {
        if engine.videoEngineKind == .vlc,
           let vlc = engine.vlcPlayer(for: .video, create: true) {
            return AnyView(
                VLCVideoSurfaceView(
                    streamPlayer: vlc,
                    isActive: !isFullScreenPresented
                )
            )
        }
        return AnyView(
            VideoSurfaceView(
                player: engine.videoPlayer,
                isActive: !isFullScreenPresented
            ) { layer in
                pictureInPicture.configure(layer: layer)
            }
        )
    }
}

extension ContentView {
    var playerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color.white.opacity(0.06))
                if engine.hasVideo {
                    VideoSurfaceContainerView(
                        engine: engine,
                        isFullScreenPresented: $showFullScreenPlayer,
                        pictureInPicture: pictureInPicture
                    )
                    if !engine.videoHasPicture, engine.videoIsAudioOnly || engine.videoState == .loading || engine.isPlaying {
                        VStack(spacing: 8) {
                            if engine.videoIsAudioOnly {
                                Image(systemName: "speaker.wave.2.fill")
                                    .font(.largeTitle)
                                    .foregroundStyle(.orange)
                                Text("هذه القناة صوتية فقط بلا صورة في صيغها المتاحة")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.white)
                                    .multilineTextAlignment(.center)
                                Text("يُسمع صوتها، لكن لا مسار صورة فيها لمشغّل iOS. جرّب قناة أخرى.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                            } else {
                                ProgressView()
                                Text(engine.videoState == .loading
                                     ? "جارٍ تحميل الصورة…"
                                     : "بانتظار ظهور الصورة…")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(16)
                        .allowsHitTesting(false)
                    }
                    VStack {
                        Spacer()
                        HStack(spacing: 8) {
                            Spacer()
                            if engine.videoEngineKind == .apple,
                               pictureInPicture.isPossible || pictureInPicture.isActive {
                                Button {
                                    pictureInPicture.toggle()
                                } label: {
                                    Image(systemName: pictureInPicture.isActive
                                          ? "pip.exit" : "pip.enter")
                                        .font(.headline)
                                        .padding(10)
                                        .background(Color.black.opacity(0.55), in: Circle())
                                        .foregroundStyle(.white)
                                }
                                .accessibilityLabel("صورة داخل صورة")
                            }
                            Button {
                                showFullScreenPlayer = true
                            } label: {
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    .font(.headline)
                                    .padding(10)
                                    .background(Color.black.opacity(0.55), in: Circle())
                                    .foregroundStyle(.white)
                            }
                            .accessibilityLabel("شاشة كاملة")
                        }
                    }
                    .padding(10)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "sportscourt")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text("حمّل رابط قناة الفيديو لتبدأ المباراة")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(height: 220)

            HStack(spacing: 8) {
                stateChip(title: "الصورة \(engine.videoEngineKind.shortTitle) من \(engine.selectionSourceName(kind: .video))",
                          state: engine.videoState, name: engine.videoName)
                stateChip(title: "الصوت \(engine.audioEngineKind.shortTitle) من \(engine.selectionSourceName(kind: .audio))",
                          state: engine.audioState, name: engine.audioName)
            }
        }
        .cardStyle()
    }

    var controlsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Button {
                    engine.togglePlayPause()
                } label: {
                    Label(engine.isPlaying ? "إيقاف" : "تشغيل المباراة",
                          systemImage: engine.isPlaying ? "pause.fill" : "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!engine.hasAnyStream)

                Button {
                    engine.syncFromLive()
                } label: {
                    Label("مزامنة من البث المباشر", systemImage: "dot.radiowaves.left.and.right")
                }
                .buttonStyle(.bordered)
                .disabled(!engine.hasAnyStream)
            }

            HStack(spacing: 8) {
                Button {
                    showFullScreenPlayer = true
                } label: {
                    Label("شاشة كاملة", systemImage: "arrow.up.left.and.arrow.down.right")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!engine.hasVideo)

                Button {
                    pictureInPicture.toggle()
                } label: {
                    Label(pictureInPicture.isActive ? "إنهاء PiP" : "صورة داخل صورة",
                          systemImage: pictureInPicture.isActive ? "pip.exit" : "pip.enter")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(!engine.hasVideo || engine.videoEngineKind == .vlc
                          || (!pictureInPicture.isPossible && !pictureInPicture.isActive))
            }

            if engine.videoEngineKind == .vlc {
                Text("محرك الصورة VLC: صورة داخل صورة غير متاحة معه وتبقى لمشغّل آبل؛ الشاشة الكاملة تعمل.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button {
                showAudioSwitch = true
            } label: {
                Label("تبديل الصوت", systemImage: "speaker.wave.2.bubble")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(!engine.hasVideo)

            streamAttemptRow(kind: .video)
            streamAttemptRow(kind: .audio)

            if let remaining = engine.waitRemaining {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("\(engine.waitDescription ?? "جارٍ ضبط المزامنة…") \(safeRoundedInt(remaining.rounded(.up), limit: 3600)) ثانية")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }

            if let message = engine.statusMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.orange)
                copyProblemLogButton
            }
        }
        .cardStyle()
    }

    /// صوت القناة الأصلي في صفحة المشغّل نفسها: كتم واضح ومنزلق مستوى،
    /// يطبق فوراً ويُحفظ، لا في الإعدادات فقط.
    var originalAudioCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("صوت القناة الأصلي")

            HStack(spacing: 12) {
                Button {
                    engine.setOriginalMuted(!engine.isOriginalMuted)
                } label: {
                    Label(engine.isOriginalMuted ? "الصوت الأصلي مكتوم" : "كتم الصوت الأصلي",
                          systemImage: engine.isOriginalMuted
                              ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(engine.isOriginalMuted ? .gray : MoalliqTheme.pink)

                Text(engine.isOriginalMuted
                     ? "مكتوم"
                     : "\(safeRoundedInt(engine.originalVolume * 100, limit: 100))٪")
                    .font(.headline)
                    .foregroundStyle(engine.isOriginalMuted ? Color.secondary : Color.white)
                    .frame(minWidth: 52)
            }

            Slider(
                value: Binding(
                    get: { engine.isOriginalMuted ? 0 : engine.originalVolume },
                    set: { engine.setOriginalVolume($0) }
                ),
                in: 0...1
            )

            Text(engine.useInternalAudio
                 ? "الصوت الداخلي مفعّل: مستوى الصوت يتبع منزلق التعليق، وكتم الأصلي هنا لا يؤثر فيه."
                 : "افتراضياً مكتوم حتى تسمع التعليق العربي وحده؛ ارفع المنزلق إن أردت أجواء الملعب بخلفية خفيفة. يُحفظ اختيارك فوراً.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .cardStyle()
    }

    /// محاولة صيغة جارية أو فشل نهائي مع زر إعادة محاولة.
    @ViewBuilder
    func streamAttemptRow(kind: StreamKind) -> some View {
        let state = kind == .video ? engine.videoState : engine.audioState
        if let attempt = engine.attemptText(for: kind), state == .loading {
            HStack(spacing: 8) {
                ProgressView()
                Text("\(kind == .video ? "الفيديو" : "التعليق"): \(attempt)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        if case .failed = state, engine.canRetry(kind: kind) {
            Button {
                engine.retryStream(kind: kind)
            } label: {
                Label(kind == .video ? "إعادة محاولة قناة الفيديو" : "إعادة محاولة صوت التعليق",
                      systemImage: "arrow.clockwise")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
    }

    var connectionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("الاتصال والصوت الداخلي")

            HStack(spacing: 8) {
                Image(systemName: engine.useInternalAudio
                      ? "checkmark.shield.fill"
                      : (engine.singleConnectionRiskSource == nil ? "link" : "exclamationmark.triangle.fill"))
                    .foregroundStyle(engine.useInternalAudio
                                     ? .green
                                     : (engine.singleConnectionRiskSource == nil ? .secondary : .orange))
                Text(engine.connectionStatusText)
                    .font(.headline)
                    .foregroundStyle(.white)
            }
            Text(engine.connectionStatusDetail)
                .font(.footnote)
                .foregroundStyle(.secondary)

            Toggle("وضع الاتصال الواحد: منع بث ثانٍ من مصدر حدّه 1 دون تأكيدي",
                   isOn: $engine.singleConnectionMode)
                .font(.subheadline)
                .foregroundStyle(.white)

            Divider().overlay(Color.white.opacity(0.12))

            Text("مسارات الصوت داخل قناة الفيديو")
                .font(.subheadline.bold())
                .foregroundStyle(.white)

            if !engine.hasVideo {
                Text("حمّل قناة الفيديو أولاً؛ إن احتوت مسارات صوت متعددة (مثل عربي/إنجليزي) ستظهر هنا، وتفعيل العربية منها يعمل باتصال واحد ومزامنة كاملة.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if engine.internalAudioTracks.isEmpty {
                Text(engine.videoState == .idle
                     ? "البث مغلق الآن لتحرير الاتصال؛ شغّل المباراة وسيُفحص صوت القناة الداخلي تلقائياً."
                     : "لا مسارات صوت ظاهرة في قناة الفيديو الحالية بعد. إن لم يظهر مسار عربي، فالأسلم عند حد اتصال واحد: اختيار الصوت من مصدر آخر، فلا يستهلك اتصالاً من اشتراك الصورة.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(engine.internalAudioTracks) { track in
                    Button {
                        engine.selectInternalAudioTrack(track.id)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: engine.useInternalAudio
                                  && engine.selectedInternalAudioTrackId == track.id
                                  ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(engine.useInternalAudio
                                                 && engine.selectedInternalAudioTrackId == track.id
                                                 ? .green : .secondary)
                            Text(track.displayName)
                                .foregroundStyle(.white)
                            if track.isArabic {
                                Text("عربي")
                                    .font(.caption.bold())
                                    .foregroundStyle(.green)
                            }
                            Spacer()
                        }
                    }
                }
                if engine.useInternalAudio {
                    Button {
                        engine.disableInternalAudio()
                    } label: {
                        Label("إيقاف الصوت الداخلي والعودة لصوت خارجي", systemImage: "speaker.wave.2")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                } else {
                    Text("اضغط مساراً لتفعيله؛ سيُغلق مشغّل الصوت الخارجي فوراً ويعمل الصوت من بث الفيديو نفسه.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Text("تنبيه صادق: قناتان مختلفتان من الخادم نفسه = بثّان = اتصالان عند المزوّد، ولا توجد حيلة محلية تلغي ذلك. وعند إيقاف التشغيل أو تبديل القناة يُغلق البث السابق فوراً حتى لا يبقى اتصال معلّق.")
                .font(.caption)
                .foregroundStyle(.orange)

            if let message = engine.connectionMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .cardStyle()
    }

    func streamCard(kind: StreamKind) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle(kind == .video ? "قناة الفيديو" : "صوت التعليق العربي")

            HStack {
                TextField(
                    kind == .video ? "رابط فيديو مباشر m3u8" : "رابط صوت مباشر",
                    text: kind == .video ? $videoURLText : $audioURLText
                )
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .environment(\.layoutDirection, .leftToRight)

                Button("تحميل") {
                    loadFromField(kind: kind)
                }
                .buttonStyle(.bordered)
            }

            Button {
                pasteAndLoad(kind: kind)
            } label: {
                Label("الصق الرابط من الحافظة وشغّله", systemImage: "doc.on.clipboard")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            if kind == .video {
                Text("كتم صوت القناة الأصلي ومستواه في بطاقة «صوت القناة الأصلي» أعلى صفحة المشغّل.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                volumeRow(kind: kind)
            }
            recentsList(kind: kind)
        }
        .cardStyle()
    }

    func volumeRow(kind: StreamKind) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(kind == .video ? "صوت القناة الأصلي" : "صوت التعليق")
                    .font(.subheadline)
                    .foregroundStyle(.white)
                Spacer()
                Text("\(safeRoundedInt((kind == .video ? engine.originalVolume : engine.commentaryVolume) * 100, limit: 100))٪")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Slider(
                value: kind == .video ? $engine.originalVolume : $engine.commentaryVolume,
                in: 0...1
            )
            if kind == .video {
                Text("افتراضياً مكتوم حتى تسمع التعليق العربي وحده؛ ارفعه إن أردت أجواء الملعب بخلفية خفيفة.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    func recentsList(kind: StreamKind) -> some View {
        let recents = kind == .video ? engine.recentVideoLinks : engine.recentAudioLinks
        return Group {
            if !recents.isEmpty {
                HStack {
                    Text("آخر الروابط")
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                    Spacer()
                    Button("مسح الكل") {
                        engine.clearRecents(kind: kind)
                    }
                    .font(.footnote)
                }
                ForEach(recents, id: \.self) { link in
                    HStack(spacing: 8) {
                        Button {
                            setField(link, kind: kind)
                            engine.load(kind: kind, urlString: link, autoplay: kind == .video)
                            selectedTab = .player
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(linkTitle(link))
                                    .font(.subheadline)
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text(link)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .environment(\.layoutDirection, .leftToRight)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Button(role: .destructive) {
                            engine.deleteRecent(link: link, kind: kind)
                        } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
            }
        }
    }

    // MARK: - المزامنة والتأخير

    var syncCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("المزامنة والتأخير")

            Text(offsetDescription(engine.targetOffset))
                .font(.headline)
                .foregroundStyle(.white)
            Text("الإزاحة الحالية: \(safeRoundedInt(engine.targetOffset, limit: 120)) ثانية (من ‎-120‎ إلى ‎+120‎) — مصدرها: \(engine.offsetSource.title)")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Button {
                engine.autoSync()
            } label: {
                if engine.isAutoSyncing {
                    HStack {
                        ProgressView()
                        Text("جارٍ حساب المزامنة من توقيت البثين…")
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    Label("مزامنة تلقائية", systemImage: "wand.and.stars")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(engine.isAutoSyncing || engine.useInternalAudio || !engine.hasVideo || !engine.hasAudio)

            if engine.useInternalAudio {
                Text("الصوت الداخلي متزامن مع الصورة أصلاً لأنه من البث نفسه، فلا حاجة لمزامنة تلقائية أو يدوية.")
                    .font(.footnote)
                    .foregroundStyle(.green)
            }

            Toggle("إعادة فحص تلقائية كل دقيقة وتصحيح الانحراف", isOn: $engine.autoRecheckEnabled)
                .font(.subheadline)
                .foregroundStyle(.white)

            if let message = engine.autoSyncMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Text("المزامنة التلقائية تعتمد على وسم التوقيت في البثين؛ إن غاب من مصدرك فالضبط اليدوي بالأسفل هو الحل، ويعمل فوق التلقائية للضبط الدقيق.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Slider(value: $sliderOffset, in: -120...120, step: 1) { editing in
                isEditingOffset = editing
                if !editing {
                    engine.setOffset(sliderOffset)
                }
            }

            HStack(spacing: 8) {
                offsetButton("-10", delta: -10)
                offsetButton("-1", delta: -1)
                Button("تصفير") {
                    engine.setOffset(0)
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
                offsetButton("+1", delta: 1)
                offsetButton("+10", delta: 10)
            }

            Text("تقديم الصوت يوقف الصورة مؤقتاً مدة الفرق، وتأخيره يوقف الصوت مؤقتاً؛ هكذا تُضبط المزامنة في بث حي لا يقبل القفز.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .cardStyle()
    }

    func offsetButton(_ title: String, delta: Double) -> some View {
        Button(title) {
            engine.adjustOffset(by: delta)
        }
        .buttonStyle(.bordered)
        .frame(maxWidth: .infinity)
        .environment(\.layoutDirection, .leftToRight)
    }


    // MARK: - تبديل الصوت: اشتراكاتي ثم قنوات الصوت

    /// مصدر قناة الصورة الشغالة حالياً، لتمييزه في خطوة اختيار الاشتراك.
    var switchPictureSourceId: UUID? {
        engine.selectedVideoRef?.sourceId
    }

    /// الاشتراك الذي اختاره المستخدم في الخطوة الأولى، إن اختار.
    var switchSelectedSource: IPTVSource? {
        guard let switchSourceId else { return nil }
        return engine.sources.first(where: { $0.id == switchSourceId })
    }

    /// ورقة تبديل الصوت أثناء التشغيل بالتدفق المطلوب حرفياً:
    /// أولاً تظهر اشتراكاتك فتختار اشتراك الصوت (الثاني مثلاً)،
    /// ثم تظهر قنواته لإضافة الصوت فقط، والصورة الشغالة على
    /// الاشتراك الأول لا تتوقف ولا يتغير اختيارها.
    var audioSwitchSheet: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    Text("الصورة تبقى شغالة من «\(engine.selectionSourceName(kind: .video))»\(engine.videoName.isEmpty ? "" : " — \(engine.videoName)"). اختر اشتراك الصوت ثم قناة التعليق، فيُبدَّل الصوت فقط ويُغلق السابق فوراً وتُعاد المزامنة.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if let library = engine.audioLibrary(id: switchAudioLibraryId) {
                        erased(audioSwitchVoicesStep(library: library))
                    } else if let source = switchSelectedSource {
                        erased(audioSwitchChannelsStep(source: source))
                    } else {
                        erased(audioSwitchSubscriptionsStep)
                    }

                    erased(audioSwitchSecondaryOptions)

                    Text(engine.connectionStatusText + " — " + engine.connectionStatusDetail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(16)
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("تبديل الصوت")
            .onAppear {
                // كل ضغطة على «تبديل الصوت» تبدأ من اشتراكاتك،
                // لا من اختيار سابق ولا من مصدر افتراضي مخفي.
                switchSearchTask?.cancel()
                audioVoiceSearchTask?.cancel()
                switchSourceId = nil
                switchAudioLibraryId = nil
                audioVoiceSearch = ""
                cachedAudioVoices = []
                cachedAudioVoicesHasMore = false
                switchSearch = ""
                switchSportsOnly = true
                cachedSwitchChannels = []
                cachedSwitchHasMore = false
            }
            .onDisappear {
                switchSearchTask?.cancel()
                audioVoiceSearchTask?.cancel()
            }
            .onChange(of: engine.channelsRevision) { _, _ in
                if switchSourceId != nil { refreshSwitchChannels() }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("إغلاق") { showAudioSwitch = false }
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .preferredColorScheme(.dark)
    }

    /// الخطوة الأولى: اشتراكاتك/مصادرك كلها بأسمائها ودورها وعدد
    /// قنواتها، تختار منها اشتراك الصوت. اشتراك الصورة الحالي مميز،
    /// وإن كان حدّه بثاً واحداً ظهر تنبيه دون منع اختياره إن أردت.
    @ViewBuilder
    var audioSwitchSubscriptionsStep: some View {
        Text("١ — اختر اشتراك الصوت")
            .font(.headline)
            .foregroundStyle(.white)
        Text("اختر الاشتراك الثاني مثلاً، فتظهر قنواته لإضافة الصوت فقط دون إيقاف الصورة.")
            .font(.caption)
            .foregroundStyle(.secondary)

        if engine.sources.count < 2 {
            VStack(alignment: .leading, spacing: 8) {
                Label("لا يوجد اشتراك ثانٍ بعد", systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(.orange)
                Text(engine.sources.isEmpty
                     ? "أضف اشتراك الصورة واشتراكاً ثانياً للصوت من الإعدادات، ثم ارجع هنا واختر اشتراك الصوت."
                     : "عندك مصدر واحد فقط. أضف اشتراكاً ثانياً للصوت من الإعدادات حتى لا يستهلك الصوت اتصالاً من اشتراك الصورة، أو اختر المصدر الحالي بالأسفل إن أردت.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button {
                    showAudioSwitch = false
                    selectedTab = .settings
                } label: {
                    Label("إضافة اشتراك من الإعدادات", systemImage: "plus.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(12)
            .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
        }

        ForEach(engine.sources) { source in
            audioSwitchSourceRow(source)
        }

        audioFilesSwitchSection
    }

    /// فتح منتقي المستندات الأصلي من أعلى وحدة تحكم. إن كنا داخل
    /// ورقة تبديل الصوت أغلقناها أولاً ثم فتحنا المنتقي، وأعدنا فتح
    /// الورقة بعد الاختيار أو الإلغاء حتى يرى المستخدم النتيجة.
    func openAudioFileImporter(fromSwitchSheet: Bool) {
        guard !engine.isImportingAudioFile else { return }
        reopenAudioSwitchAfterFileImport = fromSwitchSheet
        engine.audioFileMessage = nil
        ProblemLog.shared.log("منتقي الملفات",
                              fromSwitchSheet ? "طلب فتح المنتقي من ورقة تبديل الصوت" : "طلب فتح المنتقي من الإعدادات")
        if fromSwitchSheet {
            showAudioSwitch = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
                showAudioFileImporter = true
            }
        } else {
            showAudioFileImporter = true
        }
    }

    func reopenAudioSwitchIfNeeded() {
        let reopen = reopenAudioSwitchAfterFileImport
        reopenAudioSwitchAfterFileImport = false
        if reopen {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                showAudioSwitch = true
            }
        }
    }

    func handleAudioDocumentPick(_ url: URL) {
        engine.importAudioFile(from: url)
        reopenAudioSwitchIfNeeded()
    }

    func handleAudioDocumentCancel() {
        engine.audioFileMessage = "أُلغي اختيار الملف. لم يُستورد شيء؛ اضغط «استيراد ملف M3U» مرة أخرى، أو الصق محتوى الملف بدل رفعه."
        reopenAudioSwitchIfNeeded()
    }

    func handleAudioDocumentError(_ message: String) {
        engine.audioFileMessage = message
        reopenAudioSwitchIfNeeded()
    }

    /// بديل احتياطي: لصق محتوى ملف الصوتيات نصاً إن تعذر المنتقي.
    func openPasteAudioContent(fromSwitchSheet: Bool) {
        reopenAudioSwitchAfterPaste = fromSwitchSheet
        if fromSwitchSheet {
            showAudioSwitch = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                showPasteAudioContent = true
            }
        } else {
            showPasteAudioContent = true
        }
    }

    var pasteAudioContentSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("الصق محتوى ملف صوتيات M3U كاملاً، فيقرأه التطبيق ويحفظ كل صوتياته تلقائياً في «صوتياتي المحفوظة». المحتوى نفسه لا يُسجل في سجل المشاكل.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("اسم المكتبة (اختياري)", text: $pasteAudioContentName)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                TextEditor(text: $pasteAudioContentText)
                    .font(.caption.monospaced())
                    .frame(minHeight: 220)
                    .padding(8)
                    .background(Color.white.opacity(0.06),
                                in: RoundedRectangle(cornerRadius: 12))
                    .environment(\.layoutDirection, .leftToRight)
                HStack(spacing: 8) {
                    Button {
                        if let text = UIPasteboard.general.string {
                            pasteAudioContentText = text
                        } else {
                            engine.audioFileMessage = "الحافظة فارغة. انسخ محتوى ملف الصوتيات أولاً."
                        }
                    } label: {
                        Label("لصق من الحافظة", systemImage: "doc.on.clipboard")
                    }
                    .buttonStyle(.bordered)
                    Button {
                        let text = pasteAudioContentText
                        let name = pasteAudioContentName
                        pasteAudioContentText = ""
                        pasteAudioContentName = ""
                        showPasteAudioContent = false
                        engine.importAudioPlaylistText(text, name: name)
                        if reopenAudioSwitchAfterPaste {
                            reopenAudioSwitchAfterPaste = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                                showAudioSwitch = true
                            }
                        }
                    } label: {
                        Label("قراءة وحفظ كل الصوتيات", systemImage: "waveform.badge.plus")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(pasteAudioContentText
                        .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        || engine.isImportingAudioFile)
                }
                if let message = engine.audioFileMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
                Spacer()
            }
            .padding(16)
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("لصق محتوى ملف صوتيات")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") {
                        showPasteAudioContent = false
                        if reopenAudioSwitchAfterPaste {
                            reopenAudioSwitchAfterPaste = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                                showAudioSwitch = true
                            }
                        }
                    }
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .preferredColorScheme(.dark)
    }

    /// صوتياتي المحفوظة: كل المكتبات وأصواتها بعدّاد حي وبحث،
    /// واختيار صوت يبدّله فقط أثناء تشغيل الصورة.
    var savedAudioVoicesSheet: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    Text("\(engine.savedAudioVoicesCount) صوتاً محفوظاً في \(engine.audioLibraries.count) مكتبة، محلياً على هذا الجهاز. اختيار صوت يبدّل التعليق فقط دون إيقاف الصورة.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                        TextField("ابحث بالاسم أو رقم الصوت", text: $savedVoiceSearch)
                            .autocorrectionDisabled()
                            .submitLabel(.search)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.07),
                                in: RoundedRectangle(cornerRadius: 10))
                    if engine.audioLibraries.isEmpty {
                        Text("لا صوتيات محفوظة بعد. استورد ملف M3U من الإعدادات أو الصق محتواه.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(engine.audioLibraries) { library in
                        let voices = savedVoices(in: library)
                        if !voices.isEmpty {
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(library.name)
                                        .font(.headline)
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text("\(library.origin.title) · \(library.voices.count) صوتاً")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                Button(role: .destructive) {
                                    engine.deleteAudioLibrary(library)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .accessibilityLabel("حذف مكتبة \(library.name)")
                            }
                            ForEach(voices) { voice in
                                audioVoiceRow(voice, library: library)
                            }
                            if voices.count < library.voices.count,
                               savedVoiceSearch.trimmingCharacters(in: .whitespaces).isEmpty {
                                Text("عرض أول \(voices.count) صوتاً؛ ابحث بالاسم أو الرقم للبقية.")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    if let message = engine.audioFileMessage {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }
                .padding(16)
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("صوتياتي المحفوظة (\(engine.savedAudioVoicesCount) صوتاً)")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("إغلاق") { showSavedAudioVoices = false }
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .preferredColorScheme(.dark)
    }

    /// أصوات مكتبة مطابقة لبحث الصوتيات المحفوظة، بحد عرض 200.
    func savedVoices(in library: AudioFileLibrary) -> [AudioVoice] {
        let query = normalizedSwitchQuery(savedVoiceSearch)
        guard !query.isEmpty else { return Array(library.voices.prefix(200)) }
        let isNumber = query.allSatisfy { $0.isNumber }
        return Array(library.voices.filter { voice in
            voice.name.localizedCaseInsensitiveContains(query)
                || (voice.group?.localizedCaseInsensitiveContains(query) ?? false)
                || (isNumber && String(voice.number).hasPrefix(query))
        }.prefix(200))
    }

    /// زر نسخ سجل المشاكل السريع عند ظهور خطأ.
    var copyProblemLogButton: some View {
        Button {
            UIPasteboard.general.string = ProblemLog.shared.copyText()
            problemLogCopied = true
            ProblemLog.shared.log("سجل المشاكل", "نسخ المستخدم السجل من زر سريع")
        } label: {
            Label(problemLogCopied ? "نُسخ سجل المشاكل" : "نسخ سجل المشاكل",
                  systemImage: problemLogCopied ? "checkmark.circle.fill" : "doc.on.doc")
                .font(.caption.bold())
        }
        .buttonStyle(.bordered)
    }

    /// ملفات الصوتيات في خطوة اختيار مصدر الصوت: رفع من الجهاز أو
    /// رابط ملف، ومكتبات محفوظة بأصواتها. الصوت منها لا يستهلك
    /// اتصالاً من اشتراك الصورة.
    @ViewBuilder
    var audioFilesSwitchSection: some View {
        Divider().overlay(Color.white.opacity(0.12))
        Text("أو ملف صوتيات")
            .font(.headline)
            .foregroundStyle(.white)
        Text("ارفع ملف صوتيات من جهازك (M3U/M3U8 أو ملف صوتي) أو الصق رابط ملف صوتيات، فيقرأه التطبيق ويعرض أصواته بأسمائها: صوت 1، صوت 2 وهكذا. اختيار صوت منه يبدّل التعليق فقط دون إيقاف الصورة.")
            .font(.caption)
            .foregroundStyle(.secondary)

        Button {
            openAudioFileImporter(fromSwitchSheet: true)
        } label: {
            if engine.isImportingAudioFile {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("جارٍ قراءة ملف الصوتيات…")
                }
                .frame(maxWidth: .infinity)
            } else {
                Label("استيراد ملف M3U من الجوال", systemImage: "folder.badge.plus")
                    .frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(.borderedProminent)
        .disabled(engine.isImportingAudioFile)

        HStack(spacing: 8) {
            Button {
                engine.saveAllAudioLibraries()
            } label: {
                Label("حفظ كل صوتيات ملف", systemImage: "tray.and.arrow.down.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            Button {
                openPasteAudioContent(fromSwitchSheet: true)
            } label: {
                Label("لصق محتوى الملف", systemImage: "doc.on.clipboard")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        Button {
            showAudioSwitch = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                showSavedAudioVoices = true
            }
        } label: {
            Label("صوتياتي المحفوظة (\(engine.savedAudioVoicesCount) صوتاً)",
                  systemImage: "waveform")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)

        HStack(spacing: 8) {
            TextField("رابط ملف صوتيات أو رابط صوت مفرد", text: $audioFileLinkText)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .environment(\.layoutDirection, .leftToRight)
            Button("الصق") {
                if let text = UIPasteboard.general.string {
                    audioFileLinkText = text.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            .buttonStyle(.bordered)
            Button("استيراد") {
                engine.importAudioLink(audioFileLinkText)
                // لا يبقى الرابط ظاهراً في الحقل بعد الاستيراد؛ قد يحمل رمز وصول.
                audioFileLinkText = ""
            }
            .buttonStyle(.borderedProminent)
            .disabled(engine.isImportingAudioFile
                      || audioFileLinkText.trimmingCharacters(in: .whitespaces).isEmpty)
        }

        Text("تنبيه خصوصية: روابط ملفات الصوتيات قد تحمل رموز وصول، فلا تشاركها. تُحفظ محلياً على جهازك فقط ولا تُعرض كاملة في الواجهة.")
            .font(.caption2)
            .foregroundStyle(.orange)

        audioTokenField

        if let message = engine.audioFileMessage {
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
            copyProblemLogButton
        }

        if !engine.audioLibraries.isEmpty {
            Text("مكتبات صوتيات محفوظة")
                .font(.subheadline.bold())
                .foregroundStyle(.white)
            ForEach(engine.audioLibraries) { library in
                audioLibraryRow(library)
            }
        }
    }

    func audioLibraryRow(_ library: AudioFileLibrary) -> some View {
        HStack(spacing: 8) {
            Button {
                selectSwitchAudioLibrary(library)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Image(systemName: library.origin == .file
                              ? "folder.fill" : "link")
                            .foregroundStyle(MoalliqTheme.pink)
                        Text(library.name)
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                    Text("\(library.origin.title) · \(library.voices.count) صوتاً")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("عرض أصوات ملف \(library.name)")

            Button(role: .destructive) {
                if switchAudioLibraryId == library.id {
                    switchAudioLibraryId = nil
                }
                engine.deleteAudioLibrary(library)
            } label: {
                Image(systemName: "trash")
            }
            .accessibilityLabel("حذف مكتبة \(library.name)")
        }
        .padding(10)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
    }

    func selectSwitchAudioLibrary(_ library: AudioFileLibrary) {
        audioVoiceSearchTask?.cancel()
        switchAudioLibraryId = library.id
        audioVoiceSearch = ""
        refreshAudioVoices()
    }

    /// خطوة أصوات ملف صوتيات: بحث بالاسم أو الرقم، واختيار صوت
    /// يبدّله فقط أثناء تشغيل الصورة على الاشتراك الأول.
    @ViewBuilder
    func audioSwitchVoicesStep(library: AudioFileLibrary) -> some View {
        HStack(spacing: 8) {
            Button {
                audioVoiceSearchTask?.cancel()
                switchAudioLibraryId = nil
                audioVoiceSearch = ""
                cachedAudioVoices = []
                cachedAudioVoicesHasMore = false
            } label: {
                Label("مصادر الصوت", systemImage: "chevron.right")
            }
            .buttonStyle(.bordered)

            VStack(alignment: .leading, spacing: 2) {
                Text("أصوات «\(library.name)»")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text("\(library.voices.count) صوتاً · اختر صوتاً للتعليق فقط، الصورة لن تتوقف.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("ابحث بالاسم أو رقم الصوت", text: $audioVoiceSearch)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !audioVoiceSearch.isEmpty {
                Button {
                    audioVoiceSearch = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel("مسح البحث")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
        .onChange(of: audioVoiceSearch) { _, _ in scheduleAudioVoiceSearchRefresh() }

        if let message = engine.audioFileMessage {
            Text(message)
                .font(.footnote)
                .foregroundStyle(.orange)
        }

        if cachedAudioVoices.isEmpty {
            Text(audioVoiceSearch.trimmingCharacters(in: .whitespaces).isEmpty
                 ? "لا أصوات في هذا الملف."
                 : "لا صوت مطابق لبحثك في «\(library.name)». جرّب الاسم أو رقم الصوت.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else {
            Text(cachedAudioVoicesHasMore
                 ? "أول \(cachedAudioVoices.count) صوتاً مطابقاً؛ ضيّق البحث بالاسم أو الرقم."
                 : "\(cachedAudioVoices.count) صوتاً مطابقاً")
                .font(.caption)
                .foregroundStyle(.secondary)

            ForEach(cachedAudioVoices) { voice in
                audioVoiceRow(voice, library: library)
            }
        }
    }

    func audioVoiceRow(_ voice: AudioVoice, library: AudioFileLibrary) -> some View {
        HStack(spacing: 10) {
            Text("\(voice.number)")
                .font(.caption.bold())
                .foregroundStyle(.white)
                .frame(minWidth: 30, minHeight: 30)
                .background(MoalliqTheme.pink.opacity(0.35), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(voice.name)
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if let subtitle = voice.subtitle {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if engine.audioName == voice.name,
               engine.selectedAudioLibraryName == "ملف صوتيات «\(library.name)»" {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .accessibilityLabel("الصوت الحالي")
            }

            Button {
                if engine.switchAudio(to: voice, in: library) {
                    showAudioSwitch = false
                    showSavedAudioVoices = false
                }
            } label: {
                Label("صوت", systemImage: "speaker.wave.2.fill")
            }
            .buttonStyle(.borderedProminent)
            .accessibilityLabel("تشغيل \(voice.name) صوتاً للتعليق")
        }
        .padding(8)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
    }

    func scheduleAudioVoiceSearchRefresh() {
        audioVoiceSearchTask?.cancel()
        audioVoiceSearchTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled else { return }
            refreshAudioVoices()
        }
    }

    /// أصوات المكتبة المختارة المطابقة للبحث: حساب واحد عند تغيّر
    /// المكتبة أو البحث، بحد عرض 200، لا داخل body. البحث بالاسم أو
    /// رقم الصوت، والمطابقة الرقمية التامة تتقدم.
    func refreshAudioVoices() {
        guard let library = engine.audioLibrary(id: switchAudioLibraryId) else {
            cachedAudioVoices = []
            cachedAudioVoicesHasMore = false
            return
        }
        let query = normalizedSwitchQuery(audioVoiceSearch)
        let isNumberQuery = !query.isEmpty && query.allSatisfy { $0.isNumber }
        var exact: [AudioVoice] = []
        var matches: [AudioVoice] = []
        var total = 0
        for voice in library.voices {
            let isExact = isNumberQuery && String(voice.number) == query
            let matchesQuery = query.isEmpty
                || isExact
                || voice.name.localizedCaseInsensitiveContains(query)
                || (voice.group?.localizedCaseInsensitiveContains(query) ?? false)
                || (voice.language?.localizedCaseInsensitiveContains(query) ?? false)
                || (isNumberQuery && String(voice.number).hasPrefix(query))
            guard matchesQuery else { continue }
            total += 1
            if isExact {
                if exact.count < 200 { exact.append(voice) }
            } else if matches.count < 200 {
                matches.append(voice)
            }
        }
        cachedAudioVoices = Array((exact + matches).prefix(200))
        cachedAudioVoicesHasMore = total > cachedAudioVoices.count
    }

    func audioSwitchSourceRow(_ source: IPTVSource) -> some View {
        let isPictureSource = switchPictureSourceId == source.id
        let isCurrentAudioSource = engine.selectedAudioRef?.sourceId == source.id
        let isDefaultAudio = engine.defaultAudioSource?.id == source.id
        let isSingleStreamPicture = isPictureSource && source.maxConnections == 1

        return Button {
            selectSwitchSource(source)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: source.kind == .xtream ? "antenna.radiowaves.left.and.right" : "list.bullet.rectangle")
                        .foregroundStyle(MoalliqTheme.pink)
                    Text(source.name)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.left")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                }

                Text(audioSwitchSourceSubtitle(source))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 6) {
                    if isPictureSource {
                        StatusBadge(title: "اشتراك الصورة الحالي",
                                    systemImage: "tv.fill", color: .orange)
                    }
                    if isCurrentAudioSource {
                        StatusBadge(title: "الصوت الحالي منه",
                                    systemImage: "speaker.wave.2.fill", color: .green)
                    }
                    if let role = engine.sourceRoleText(source) {
                        StatusBadge(title: role,
                                    systemImage: isDefaultAudio ? "speaker.wave.2" : "tv",
                                    color: MoalliqTheme.pink)
                    }
                }

                if isSingleStreamPicture {
                    Label("تنبيه: هذا اشتراك الصورة وحدّه بث واحد؛ اختيار الصوت منه قد يفتح بثاً ثانياً وسيظهر تحذير الاتصال الواحد قبل التشغيل. الأسلم اختيار اشتراك ثانٍ.",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .multilineTextAlignment(.leading)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isPictureSource ? Color.orange.opacity(0.55) : Color.white.opacity(0.08),
                            lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("اختيار \(source.name) اشتراكاً للصوت")
    }

    func audioSwitchSourceSubtitle(_ source: IPTVSource) -> String {
        var parts = [source.kind.title]
        if engine.loadingSourceId == source.id,
           engine.channelsBySource[source.id] == nil {
            parts.append("جارٍ تحميل قنواته…")
        } else if let count = engine.channelCount(for: source) {
            parts.append("\(count) قناة")
        } else {
            parts.append("لم تُحمَّل قنواته بعد")
        }
        if let maxConnections = source.maxConnections {
            parts.append("حد الاتصالات: \(maxConnections)")
        }
        return parts.joined(separator: " · ")
    }

    func selectSwitchSource(_ source: IPTVSource) {
        switchSearchTask?.cancel()
        switchSourceId = source.id
        switchSearch = ""
        switchSportsOnly = true
        cachedSwitchChannels = []
        cachedSwitchHasMore = false
        if engine.channelsBySource[source.id] == nil {
            engine.loadChannels(for: source)
        }
        refreshSwitchChannels()
    }

    /// الخطوة الثانية: قنوات الاشتراك المختار لإضافة/تبديل الصوت فقط،
    /// ببحث فوري بالاسم أو رقم القناة وفلتر رياضية افتراضي.
    @ViewBuilder
    func audioSwitchChannelsStep(source: IPTVSource) -> some View {
        HStack(spacing: 8) {
            Button {
                switchSearchTask?.cancel()
                audioVoiceSearchTask?.cancel()
                switchSourceId = nil
                switchAudioLibraryId = nil
                audioVoiceSearch = ""
                cachedAudioVoices = []
                cachedAudioVoicesHasMore = false
                switchSearch = ""
                cachedSwitchChannels = []
                cachedSwitchHasMore = false
            } label: {
                Label("اشتراكاتي", systemImage: "chevron.right")
            }
            .buttonStyle(.bordered)

            VStack(alignment: .leading, spacing: 2) {
                Text("٢ — قنوات «\(source.name)» للصوت فقط")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text("اختر قناة التعليق؛ الصورة الشغالة لن تتوقف ولن يتغير اختيارها.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        if switchPictureSourceId == source.id, source.maxConnections == 1 {
            Label("هذا اشتراك الصورة نفسه وحدّه بث واحد؛ عند اختيار قناة سيظهر تحذير الاتصال الواحد قبل فتح الصوت، ويمكنك الرجوع لاشتراكاتك واختيار اشتراك ثانٍ.",
                  systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.orange)
                .padding(10)
                .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
        }

        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("ابحث بالاسم أو رقم القناة", text: $switchSearch)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !switchSearch.isEmpty {
                Button {
                    switchSearch = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel("مسح البحث")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
        .onChange(of: switchSearch) { _, _ in scheduleSwitchSearchRefresh() }

        Picker("نوع القنوات", selection: $switchSportsOnly) {
            Text("القنوات الرياضية").tag(true)
            Text("إظهار الكل").tag(false)
        }
        .pickerStyle(.segmented)
        .onChange(of: switchSportsOnly) { _, _ in refreshSwitchChannels() }

        if engine.channelsBySource[source.id] == nil {
            Button {
                engine.loadChannels(for: source)
            } label: {
                if engine.loadingSourceId == source.id {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("جارٍ تحميل قنوات «\(source.name)»…")
                    }
                    .frame(maxWidth: .infinity)
                } else if engine.loadingSourceId != nil {
                    Label("جارٍ تحميل مصدر آخر؛ انتظر ثم حمّل قنوات هذا الاشتراك",
                          systemImage: "hourglass")
                        .frame(maxWidth: .infinity)
                } else {
                    Label("تحميل قنوات «\(source.name)»", systemImage: "arrow.down.circle")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered)
            .disabled(engine.loadingSourceId != nil)
        } else if cachedSwitchChannels.isEmpty {
            Text(audioSwitchEmptyText(source: source))
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else {
            Text(cachedSwitchHasMore
                 ? "أول \(cachedSwitchChannels.count) قناة مطابقة؛ ضيّق البحث بالاسم أو الرقم للوصول لقناتك."
                 : "\(cachedSwitchChannels.count) قناة مطابقة")
                .font(.caption)
                .foregroundStyle(.secondary)

            ForEach(cachedSwitchChannels) { channel in
                audioSwitchChannelRow(channel)
            }
        }
    }

    func audioSwitchEmptyText(source: IPTVSource) -> String {
        if engine.channelsBySource[source.id]?.isEmpty == true {
            return "لا قنوات محمّلة في «\(source.name)». حدّث المصدر من الإعدادات ثم ارجع."
        }
        if !switchSearch.trimmingCharacters(in: .whitespaces).isEmpty {
            return switchSportsOnly
                ? "لا قناة رياضية مطابقة لبحثك في «\(source.name)». جرّب رقم القناة، أو اختر «إظهار الكل»."
                : "لا قنوات مطابقة لبحثك في «\(source.name)». تأكد من الاسم أو رقم القناة."
        }
        return switchSportsOnly
            ? "لا قنوات رياضية ظاهرة في «\(source.name)». اختر «إظهار الكل» أو ابحث برقم القناة."
            : "لا قنوات في «\(source.name)»."
    }

    func audioSwitchChannelRow(_ channel: SourceChannel) -> some View {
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

            if engine.isSelected(channel, kind: .audio) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .accessibilityLabel("الصوت الحالي")
            }

            Button {
                engine.switchAudio(to: channel)
                showAudioSwitch = false
            } label: {
                Label("صوت", systemImage: "speaker.wave.2.fill")
            }
            .buttonStyle(.borderedProminent)
            .accessibilityLabel("إضافة صوت قناة \(channel.name)")
        }
        .padding(8)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
    }

    /// خيارات ثانوية في الورقة نفسها دون إزاحة التدفق الأساسي:
    /// مسارات الصوت الداخلية، لصق رابط صوت، وقنوات صوت المباراة الحالية.
    @ViewBuilder
    var audioSwitchSecondaryOptions: some View {
        Divider().overlay(Color.white.opacity(0.12))
        Text("خيارات أخرى")
            .font(.subheadline.bold())
            .foregroundStyle(.white)

        if !engine.internalAudioTracks.isEmpty {
            Text("مسارات الصوت داخل قناة الفيديو (اتصال واحد)")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            ForEach(engine.internalAudioTracks) { track in
                Button {
                    engine.selectInternalAudioTrack(track.id)
                    showAudioSwitch = false
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: engine.useInternalAudio
                              && engine.selectedInternalAudioTrackId == track.id
                              ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(.green)
                        Text(track.displayName)
                            .foregroundStyle(.white)
                        if track.isArabic {
                            Text("عربي")
                                .font(.caption.bold())
                                .foregroundStyle(.green)
                        }
                        Spacer()
                    }
                }
            }
        }

        Text("لصق رابط صوت مباشر")
            .font(.caption.bold())
            .foregroundStyle(.secondary)
        HStack {
            TextField("رابط صوت التعليق", text: $switchPasteLink)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .environment(\.layoutDirection, .leftToRight)
            Button("الصق") {
                if let text = UIPasteboard.general.string {
                    switchPasteLink = text.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            .buttonStyle(.bordered)
            Button("تبديل") {
                if engine.switchAudio(toDirectLink: switchPasteLink) {
                    showAudioSwitch = false
                }
            }
            .buttonStyle(.borderedProminent)
        }

        if let match = engine.currentMatch, !match.entries.isEmpty {
            Text("قنوات صوت المباراة الحالية: \(match.title)")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            ForEach(match.entries) { entry in
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.channel.name)
                            .font(.subheadline)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text([entry.channel.numberLabel, entry.languageGuess,
                              engine.sourceName(forSourceId: entry.channel.sourceId)]
                            .compactMap { $0 }.joined(separator: " · "))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if engine.isSelected(entry.channel, kind: .audio) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                    Button {
                        engine.switchAudio(to: entry.channel)
                        showAudioSwitch = false
                    } label: {
                        Label("صوت", systemImage: "speaker.wave.2.fill")
                    }
                    .buttonStyle(.bordered)
                }
                .padding(8)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    /// تأجيل حساب البحث قليلاً حتى لا تُفلتر قائمة ضخمة مع كل حرف،
    /// مع بقاء النتائج مخزنة خارج مسار الرسم وبحد 50 قناة.
    func scheduleSwitchSearchRefresh() {
        switchSearchTask?.cancel()
        switchSearchTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled else { return }
            refreshSwitchChannels()
        }
    }

    /// نتائج قنوات اشتراك الصوت المختار: حساب واحد عند تغيّر
    /// الاشتراك أو البحث أو فلتر الرياضية أو البيانات، بحد 50 نتيجة،
    /// لا داخل body. البحث بالاسم أو التصنيف أو رقم القناة (num)،
    /// وعند غياب الرقم بمعرّف البث (stream_id) الموسوم «معرّف» في الصف.
    func refreshSwitchChannels() {
        guard let sourceId = switchSourceId,
              let channels = engine.channelsBySource[sourceId] else {
            cachedSwitchChannels = []
            cachedSwitchHasMore = false
            return
        }

        let query = normalizedSwitchQuery(switchSearch)
        let isNumberQuery = !query.isEmpty && query.allSatisfy { $0.isNumber }
        var exactNumberMatches: [SourceChannel] = []
        var matches: [SourceChannel] = []
        var totalMatches = 0
        exactNumberMatches.reserveCapacity(50)
        matches.reserveCapacity(50)

        for channel in channels {
            if switchSportsOnly,
               !isSportsChannel(name: channel.name, group: channel.group) {
                continue
            }

            let channelNumber = channel.channelNumber.map(String.init)
            let streamId = channel.streamId.map(String.init)
            let isExactNumber = isNumberQuery
                && (channelNumber == query || streamId == query)
            let matchesQuery = query.isEmpty
                || isExactNumber
                || channel.name.localizedCaseInsensitiveContains(query)
                || (channel.group?.localizedCaseInsensitiveContains(query) ?? false)
                || (isNumberQuery
                    && ((channelNumber?.hasPrefix(query) ?? false)
                        || (streamId?.hasPrefix(query) ?? false)))
            guard matchesQuery else { continue }

            totalMatches += 1
            if isExactNumber {
                if exactNumberMatches.count < 50 {
                    exactNumberMatches.append(channel)
                }
            } else if matches.count < 50 {
                matches.append(channel)
            }

            // بحث الاسم/التصفح يتوقف عند أول 51 مطابقة حفاظاً على
            // الأداء؛ بحث الرقم يكمل المسح حتى لا يضيع الرقم المطابق
            // تماماً إن جاء متأخراً في قائمة ضخمة.
            if !isNumberQuery, totalMatches > 50 { break }
            if exactNumberMatches.count >= 50, matches.count >= 50 { break }
        }

        cachedSwitchChannels = Array((exactNumberMatches + matches).prefix(50))
        cachedSwitchHasMore = totalMatches > cachedSwitchChannels.count
    }

    /// توحيد الأرقام العربية والمشرقية في البحث إلى أرقام لاتينية،
    /// حتى يعمل البحث برقم القناة بأي لوحة مفاتيح.
    func normalizedSwitchQuery(_ text: String) -> String {
        let digits: [Character: Character] = [
            "٠": "0", "١": "1", "٢": "2", "٣": "3", "٤": "4",
            "٥": "5", "٦": "6", "٧": "7", "٨": "8", "٩": "9",
            "۰": "0", "۱": "1", "۲": "2", "۳": "3", "۴": "4",
            "۵": "5", "۶": "6", "۷": "7", "۸": "8", "۹": "9"
        ]
        return String(text.trimmingCharacters(in: .whitespacesAndNewlines)
            .map { digits[$0] ?? $0 })
    }
}
