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


    var audioSwitchSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("بدّل صوت التعليق دون إيقاف الصورة. يُغلق البث الصوتي السابق فوراً وتُعاد المزامنة، ويعمل تحذير الاتصال الواحد إن كان الصوت الجديد من اشتراك الصورة نفسه وحدّه 1.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if let match = engine.currentMatch, !match.entries.isEmpty {
                        Text("قنوات صوت مباراة: \(match.title)")
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                        ForEach(match.entries) { entry in
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.channel.name)
                                        .font(.subheadline)
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text([entry.channel.numberLabel, entry.languageGuess]
                                        .compactMap { $0 }.joined(separator: " · "))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                if engine.isSelected(entry.channel, kind: .audio) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                }
                                Button("استمع") {
                                    engine.switchAudio(to: entry.channel)
                                    showAudioSwitch = false
                                }
                                .buttonStyle(.borderedProminent)
                            }
                            .padding(8)
                            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
                        }
                    } else {
                        Text("لا مباراة مفتوحة من «مباريات اليوم» بعد. افتح مباراة من القسم بالأسفل لتظهر قنوات صوتها هنا، أو الصق رابط صوت مباشر.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    Divider().overlay(Color.white.opacity(0.12))
                    Text("صوت من اشتراك ثانٍ")
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                    Text("اختر مصدر الصوت (افتراضياً مصدر الصوت الافتراضي) وابحث في قنواته؛ الصورة تبقى من اشتراكها، اتصال واحد في كل اشتراك.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if engine.sources.isEmpty {
                        Text("لا مصادر محفوظة بعد؛ أضف اشتراكاً ثانياً من الإعدادات وعيّنه مصدر الصوت الافتراضي.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("مصدر الصوت", selection: Binding(
                            get: { switchSourceId ?? engine.defaultAudioSource?.id },
                            set: { newValue in
                                switchSourceId = newValue
                                if let newValue,
                                   let source = engine.sources.first(where: { $0.id == newValue }),
                                   engine.channelsBySource[newValue] == nil {
                                    engine.loadChannels(for: source)
                                }
                                refreshSwitchChannels()
                            }
                        )) {
                            ForEach(engine.sources) { source in
                                Text(engine.sourceRoleText(source).map { "\(source.name) — \($0)" }
                                     ?? source.name)
                                    .tag(Optional(source.id))
                            }
                        }
                        .pickerStyle(.menu)
                        TextField("ابحث في قنوات مصدر الصوت", text: $switchSearch)
                            .textFieldStyle(.roundedBorder)
                            .autocorrectionDisabled()
                            .onChange(of: switchSearch) { _, _ in refreshSwitchChannels() }
                        if let sourceId = switchSourceId ?? engine.defaultAudioSource?.id,
                           engine.channelsBySource[sourceId] == nil {
                            Button {
                                if let source = engine.sources.first(where: { $0.id == sourceId }) {
                                    engine.loadChannels(for: source)
                                }
                            } label: {
                                if engine.loadingSourceId == sourceId {
                                    HStack { ProgressView(); Text("جارٍ تحميل القنوات…") }
                                        .frame(maxWidth: .infinity)
                                } else {
                                    Label("تحميل قنوات مصدر الصوت", systemImage: "arrow.down.circle")
                                        .frame(maxWidth: .infinity)
                                }
                            }
                            .buttonStyle(.bordered)
                            .disabled(engine.loadingSourceId != nil)
                        } else if cachedSwitchChannels.isEmpty {
                            Text(switchSearch.trimmingCharacters(in: .whitespaces).isEmpty
                                 ? "اكتب اسم قناة التعليق للبحث في مصدر الصوت، أو تصفح قنواته الرياضية بالأسفل عند توفرها."
                                 : "لا قنوات مطابقة لبحثك في مصدر الصوت.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        ForEach(cachedSwitchChannels) { channel in
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(channel.name)
                                        .font(.subheadline)
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text([channel.numberLabel, channel.group,
                                          engine.sourceName(forSourceId: channel.sourceId)]
                                        .compactMap { $0 }.joined(separator: " · "))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                if engine.isSelected(channel, kind: .audio) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                }
                                Button("استمع") {
                                    engine.switchAudio(to: channel)
                                    showAudioSwitch = false
                                }
                                .buttonStyle(.borderedProminent)
                            }
                            .padding(8)
                            .background(Color.white.opacity(0.05),
                                        in: RoundedRectangle(cornerRadius: 10))
                        }
                    }

                    if !engine.internalAudioTracks.isEmpty {
                        Divider().overlay(Color.white.opacity(0.12))
                        Text("مسارات الصوت داخل قناة الفيديو (اتصال واحد)")
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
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

                    Divider().overlay(Color.white.opacity(0.12))

                    Text("لصق رابط صوت مباشر")
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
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

                    Text(engine.connectionStatusText + " — " + engine.connectionStatusDetail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(16)
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("تبديل الصوت")
            .onAppear {
                if switchSourceId == nil {
                    switchSourceId = engine.defaultAudioSource?.id
                }
                if let source = engine.defaultAudioSource,
                   engine.channelsBySource[source.id] == nil {
                    engine.loadChannels(for: source)
                }
                refreshSwitchChannels()
            }
            .onChange(of: engine.channelsRevision) { _, _ in refreshSwitchChannels() }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("إغلاق") { showAudioSwitch = false }
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .preferredColorScheme(.dark)
    }


    /// نتائج بحث صوت الاشتراك الثاني: حساب واحد عند تغيّر المصدر أو
    /// البحث أو البيانات، بحد 50 نتيجة، لا داخل مسار الرسم.
    func refreshSwitchChannels() {
        guard let sourceId = switchSourceId ?? engine.defaultAudioSource?.id,
              let channels = engine.channelsBySource[sourceId] else {
            cachedSwitchChannels = []
            return
        }
        let query = switchSearch.trimmingCharacters(in: .whitespaces)
        var result: [SourceChannel] = []
        result.reserveCapacity(50)
        for channel in channels {
            if query.isEmpty {
                // بلا بحث: القنوات الرياضية من مصدر الصوت أولاً.
                guard isSportsChannel(name: channel.name, group: channel.group) else { continue }
            } else if !channel.name.localizedCaseInsensitiveContains(query),
                      !(channel.group?.localizedCaseInsensitiveContains(query) ?? false) {
                continue
            }
            result.append(channel)
            if result.count >= 50 { break }
        }
        cachedSwitchChannels = result
    }
}
