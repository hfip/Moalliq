import AVKit
import SwiftUI
import UIKit

extension ContentView {
    var playerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color.white.opacity(0.06))
                if engine.hasVideo {
                    VideoSurfaceView(player: engine.videoPlayer,
                                     isActive: !showFullScreenPlayer) { layer in
                        pictureInPicture.configure(layer: layer)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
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
                            if pictureInPicture.isPossible || pictureInPicture.isActive {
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
                stateChip(title: "الصورة من \(engine.selectionSourceName(kind: .video))",
                          state: engine.videoState, name: engine.videoName)
                stateChip(title: "الصوت من \(engine.selectionSourceName(kind: .audio))",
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
                .disabled(!engine.hasVideo
                          || (!pictureInPicture.isPossible && !pictureInPicture.isActive))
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
                    Text("\(engine.waitDescription ?? "جارٍ ضبط المزامنة…") \(Int(remaining.rounded(.up))) ثانية")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }

            if let message = engine.statusMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.orange)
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
                     : "\(Int(engine.originalVolume * 100))٪")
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
                Text("\(Int((kind == .video ? engine.originalVolume : engine.commentaryVolume) * 100))٪")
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
                            engine.load(kind: kind, urlString: link)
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
            Text("الإزاحة الحالية: \(Int(engine.targetOffset)) ثانية (من ‎-120‎ إلى ‎+120‎) — مصدرها: \(engine.offsetSource.title)")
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

                    if let source = switchSelectedSource {
                        audioSwitchChannelsStep(source: source)
                    } else {
                        audioSwitchSubscriptionsStep
                    }

                    audioSwitchSecondaryOptions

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
                switchSourceId = nil
                switchSearch = ""
                switchSportsOnly = true
                cachedSwitchChannels = []
                cachedSwitchHasMore = false
            }
            .onDisappear {
                switchSearchTask?.cancel()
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
                switchSourceId = nil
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
