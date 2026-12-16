import AVKit
import SwiftUI
import UIKit

/// واجهة «معلّق»: مزامنة قناة فيديو مباشرة مع صوت تعليق عربي منفصل.
/// كل الروابط يدخلها المستخدم بنفسه؛ لا قنوات مدمجة في التطبيق.
struct ContentView: View {
    @StateObject private var engine = MatchEngine()

    @State private var videoURLText = ""
    @State private var audioURLText = ""
    @State private var channelSearch = ""
    @State private var sliderOffset: Double = 0
    @State private var isEditingOffset = false

    // مصادر القنوات
    @State private var newSourceKind: SourceKind = .xtream
    @State private var newSourceName = ""
    @State private var newSourceHost = ""
    @State private var newSourceUsername = ""
    @State private var newSourcePassword = ""
    @State private var newSourcePlaylistURL = ""
    @State private var selectedSourceId: UUID?
    @State private var channelTab = 0
    @State private var categoryFilter: String?

    // مباريات اليوم وتبديل الصوت السريع
    @State private var showMatchDetail = false
    @State private var showAudioSwitch = false
    @State private var matchAddSearch = ""
    @State private var matchPasteLink = ""
    @State private var switchPasteLink = ""

    // محرر القناة المدمجة
    @State private var showMergedEditor = false
    @State private var editingSetupId: UUID?
    @State private var mergedName = ""
    @State private var mergedVideoDelayMs = 0
    @State private var mergedAudioDelayMs = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                playerCard
                controlsCard
                matchesCard
                connectionCard
                howToCard
                sourcesCard
                channelsCard
                streamCard(kind: .video)
                streamCard(kind: .audio)
                syncCard
                setupsCard
                footerNote
            }
            .padding(16)
        }
        .background(
            LinearGradient(
                colors: [Color(red: 0.05, green: 0.07, blue: 0.12), Color.black],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        )
        .onChange(of: engine.targetOffset) { _, newValue in
            if !isEditingOffset {
                sliderOffset = newValue
            }
        }
        .sheet(isPresented: $showMergedEditor) {
            mergedEditorSheet
        }
        .sheet(isPresented: $showMatchDetail) {
            matchDetailSheet
        }
        .sheet(isPresented: $showAudioSwitch) {
            audioSwitchSheet
        }
        .confirmationDialog(
            "تحذير: حد الاتصالات واحد",
            isPresented: Binding(
                get: { engine.connectionWarning != nil },
                set: { if !$0 { engine.cancelConnectionWarning() } }
            ),
            titleVisibility: .visible
        ) {
            Button("تجربة مسارات الصوت الداخلية") {
                engine.tryInternalAudioFromWarning()
            }
            Button("اختيار الصوت من مصدر آخر") {
                engine.chooseOtherAudioSourceFromWarning()
            }
            Button("المتابعة على مسؤوليتي", role: .destructive) {
                engine.confirmConnectionWarning()
            }
            Button("إلغاء", role: .cancel) {
                engine.cancelConnectionWarning()
            }
        } message: {
            Text(engine.connectionWarning?.message ?? "")
        }
    }

    // MARK: - الترويسة والمشغّل

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("معلّق")
                .font(.largeTitle.bold())
                .foregroundStyle(.white)
            Text("شاهد المباراة بصورة القناة وصوت المعلّق العربي، متزامنين.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var playerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color.white.opacity(0.06))
                if engine.hasVideo {
                    VideoPlayer(player: engine.videoPlayer)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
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
                stateChip(title: "الفيديو", state: engine.videoState, name: engine.videoName)
                stateChip(title: "التعليق", state: engine.audioState, name: engine.audioName)
            }
        }
        .cardStyle()
    }

    private func stateChip(title: String, state: StreamState, name: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            Text(name.isEmpty ? state.title : "\(state.title) — \(name)")
                .font(.footnote)
                .foregroundStyle(stateColor(state))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }

    private func stateColor(_ state: StreamState) -> Color {
        switch state {
        case .idle: return .secondary
        case .loading: return .orange
        case .ready: return .green
        case .failed: return .red
        }
    }

    private var controlsCard: some View {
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

            Button {
                showAudioSwitch = true
            } label: {
                Label("تبديل الصوت", systemImage: "speaker.wave.2.bubble")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(!engine.hasVideo)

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

    // MARK: - الاتصال الواحد ومسارات الصوت الداخلية

    private var connectionCard: some View {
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

    private var footerNote: some View {
        Text("كل المصادر والروابط منك؛ لا اشتراكات أو قنوات مدمجة في «معلّق».")
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    private var howToCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("طريقة الاستخدام")
            Text("١ — أضف مصدر قنواتك: اشتراك IPTV (Xtream) أو قائمة M3U باسم، ويمكنك إضافة مصادر متعددة.")
            Text("٢ — من قائمة القنوات اختر القناة الأجنبية بزر «صورة» وقناة التعليق العربي بزر «صوت»، ولو من مصدرين مختلفين.")
            Text("٣ — إن كان حد اشتراكك اتصالاً واحداً: جرّب أولاً مسار الصوت العربي داخل قناة الفيديو من بطاقة «الاتصال والصوت الداخلي»، أو اختر الصوت من مصدر آخر؛ قناتان من الاشتراك نفسه قد تُحسبان اتصالين.")
            Text("٤ — اضغط «تشغيل المباراة» ثم «مزامنة تلقائية» للصوت الخارجي؛ وإن سبق التعليق الصورة أو تأخر، اضبط يدوياً حتى يتطابقا. الصوت الداخلي لا يحتاج مزامنة.")
            Text("٥ — احفظ اختيارك «قناة مدمجة» باسم اختياري مع تأخير بدء كل مصدر، لاستعادتها بضغطة قبل كل مباراة.")
            Text("٦ — أو من «مباريات اليوم»: حمّل دليل اشتراكك، افتح المباراة، واختر قناة الصورة وقناة الصوت من القنوات الناقلة بأرقامها، وبدّل الصوت أثناء المشاهدة بزر «تبديل الصوت» دون قطع الصورة.")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .cardStyle()
    }

    // MARK: - بطاقتا الفيديو والصوت

    private func streamCard(kind: StreamKind) -> some View {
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

            volumeRow(kind: kind)
            recentsList(kind: kind)
        }
        .cardStyle()
    }

    private func volumeRow(kind: StreamKind) -> some View {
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

    private func recentsList(kind: StreamKind) -> some View {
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

    private var syncCard: some View {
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

    private func offsetButton(_ title: String, delta: Double) -> some View {
        Button(title) {
            engine.adjustOffset(by: delta)
        }
        .buttonStyle(.bordered)
        .frame(maxWidth: .infinity)
        .environment(\.layoutDirection, .leftToRight)
    }


    // MARK: - مباريات اليوم من دليل البرامج

    private var matchesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("مباريات اليوم")

            if engine.xtreamSources.isEmpty {
                Text("أضف اشتراك IPTV (Xtream) في بطاقة «مصادر القنوات» أولاً؛ مباريات اليوم تُبنى من دليل برامج اشتراكك، والقنوات الناقلة لكل مباراة تظهر بأرقامها ولغاتها.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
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

    private func matchStatusText(_ match: MatchEvent) -> String {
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

    private func matchRow(_ match: MatchEvent) -> some View {
        HStack(spacing: 10) {
            Image(systemName: match.isLive() ? "dot.radiowaves.left.and.right" : "sportscourt")
                .foregroundStyle(match.isLive() ? Color.red : Color.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(match.title)
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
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
    private var matchDetailSheet: some View {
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

    private var matchAddCandidates: [SourceChannel] {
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

    private func matchEntryRow(_ entry: MatchChannelEntry, removable: Bool) -> some View {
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
            }
            .buttonStyle(.bordered)
            .tint(isVideo ? .green : nil)

            Button("صوت") {
                engine.switchAudio(to: channel)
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
    private var audioSwitchSheet: some View {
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
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("إغلاق") { showAudioSwitch = false }
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .preferredColorScheme(.dark)
    }

    // MARK: - مصادر القنوات

    private var sourcesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("مصادر القنوات")

            if engine.sources.isEmpty {
                Text("لا مصادر محفوظة بعد. أضف اشتراك IPTV أو قائمة M3U بالأسفل؛ يمكنك إضافة مصادر متعددة واختيار الصورة من مصدر والصوت من آخر.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(engine.sources) { source in
                    HStack(spacing: 8) {
                        Button {
                            selectedSourceId = source.id
                            categoryFilter = nil
                            if engine.channelsBySource[source.id] == nil {
                                engine.loadChannels(for: source)
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(source.name)
                                        .font(.subheadline.bold())
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    if selectedSourceId == source.id {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(.green)
                                    }
                                }
                                Text(sourceSubtitle(source))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                if let summary = engine.accountSummaryBySource[source.id] {
                                    Text(summary)
                                        .font(.caption2)
                                        .foregroundStyle(.green)
                                        .lineLimit(1)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        if engine.loadingSourceId == source.id {
                            ProgressView()
                        } else {
                            Button {
                                engine.loadChannels(for: source)
                            } label: {
                                Image(systemName: "arrow.clockwise")
                            }
                            .buttonStyle(.bordered)
                        }
                        Button(role: .destructive) {
                            engine.deleteSource(source)
                            if selectedSourceId == source.id { selectedSourceId = nil }
                        } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
            }

            Divider().overlay(Color.white.opacity(0.12))

            Text("إضافة مصدر جديد")
                .font(.subheadline.bold())
                .foregroundStyle(.white)

            Picker("نوع المصدر", selection: $newSourceKind) {
                ForEach(SourceKind.allCases) { kind in
                    Text(kind.title).tag(kind)
                }
            }
            .pickerStyle(.segmented)

            TextField("اسم المصدر (اختياري)، مثل: اشتراكي", text: $newSourceName)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()

            if newSourceKind == .xtream {
                TextField("الخادم، مثل: http://example.com:8080", text: $newSourceHost)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .environment(\.layoutDirection, .leftToRight)
                TextField("اسم المستخدم", text: $newSourceUsername)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .environment(\.layoutDirection, .leftToRight)
                SecureField("كلمة المرور (تُحفظ في Keychain فقط)", text: $newSourcePassword)
                    .textFieldStyle(.roundedBorder)
                    .environment(\.layoutDirection, .leftToRight)
            } else {
                HStack {
                    TextField("رابط قائمة M3U", text: $newSourcePlaylistURL)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .environment(\.layoutDirection, .leftToRight)
                    Button {
                        if let text = UIPasteboard.general.string {
                            newSourcePlaylistURL = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        }
                    } label: {
                        Image(systemName: "doc.on.clipboard")
                    }
                    .buttonStyle(.bordered)
                }
            }

            Button {
                if engine.addSource(name: newSourceName, kind: newSourceKind,
                                    host: newSourceHost, username: newSourceUsername,
                                    password: newSourcePassword,
                                    playlistURL: newSourcePlaylistURL) {
                    selectedSourceId = engine.sources.last?.id
                    newSourceName = ""
                    newSourcePassword = ""
                }
            } label: {
                Label("حفظ المصدر وتحميل قنواته", systemImage: "plus.circle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)

            if let message = engine.sourceMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .cardStyle()
    }

    private func sourceSubtitle(_ source: IPTVSource) -> String {
        var parts = [source.kind.title]
        if let count = engine.channelCount(for: source) {
            parts.append("\(count) قناة")
        } else {
            parts.append("لم تُحمَّل قنواته بعد")
        }
        if let maxConnections = source.maxConnections {
            parts.append("حد الاتصالات: \(maxConnections)")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: - متصفح القنوات

    private var selectedSource: IPTVSource? {
        if let selectedSourceId,
           let source = engine.sources.first(where: { $0.id == selectedSourceId }) {
            return source
        }
        return engine.sources.first
    }

    private var browsedChannels: [SourceChannel] {
        guard let source = selectedSource else { return [] }
        var all = engine.channelsBySource[source.id] ?? []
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
        return Array(all.prefix(200))
    }

    private var channelsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("قنوات المصدر")

            selectionSummary

            if engine.sources.isEmpty {
                Text("أضف مصدراً من البطاقة السابقة لتظهر قنواته هنا.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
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
                        Text("لا قنوات مطابقة لبحثك أو تصنيفك.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(browsedChannels) { channel in
                            channelRow(channel)
                        }
                        Text("يظهر أول 200 قناة مطابقة؛ ضيّق البحث أو التصنيف للوصول لبقيتها.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    let saved = channelTab == 1 ? engine.favoriteChannels : engine.recentChannels
                    if saved.isEmpty {
                        Text(channelTab == 1
                             ? "لا قنوات مفضلة بعد؛ اضغط نجمة أي قناة لإضافتها."
                             : "لا قنوات حديثة بعد؛ اختر قناة وستظهر هنا.")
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

    private var selectionSummary: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: engine.selectedVideoRef == nil ? "tv" : "checkmark.circle.fill")
                    .foregroundStyle(engine.selectedVideoRef == nil ? Color.secondary : Color.green)
                Text("قناة الصورة: \(engine.selectedVideoRef?.channelName ?? (engine.videoName.isEmpty ? "لم تُختر بعد" : engine.videoName))")
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            HStack(spacing: 6) {
                Image(systemName: engine.selectedAudioRef == nil ? "speaker.wave.2" : "checkmark.circle.fill")
                    .foregroundStyle(engine.selectedAudioRef == nil ? Color.secondary : Color.green)
                Text(engine.useInternalAudio
                     ? "قناة الصوت: مسار داخلي في قناة الفيديو (اتصال واحد)"
                     : "قناة الصوت: \(engine.selectedAudioRef?.channelName ?? (engine.audioName.isEmpty ? "لم تُختر بعد" : engine.audioName))")
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }

    private func channelRow(_ channel: SourceChannel) -> some View {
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
                if let group = channel.group {
                    Text(group)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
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
            }
            .buttonStyle(.bordered)
            .tint(isVideo ? .green : nil)

            Button("صوت") {
                engine.selectChannel(channel, as: .audio)
            }
            .buttonStyle(.bordered)
            .tint(isAudio ? .green : nil)
        }
    }

    private func savedChannelRow(_ item: SavedChannel) -> some View {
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
            }
            .buttonStyle(.bordered)

            Button("صوت") {
                engine.selectSavedChannel(item, as: .audio)
            }
            .buttonStyle(.bordered)
        }
    }

    // MARK: - القنوات المدمجة المحفوظة

    private var setupsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("القنوات المدمجة")

            Text("قناة مدمجة تجمع قناة صورة وقناة صوت وتأخير بدء كل منهما وإزاحة المزامنة، لتشغيل مباراتك بضغطة واحدة.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button {
                editingSetupId = nil
                mergedName = ""
                mergedVideoDelayMs = engine.videoDelayMs
                mergedAudioDelayMs = engine.audioDelayMs
                showMergedEditor = true
            } label: {
                Label("إنشاء قناة مدمجة من الاختيار الحالي", systemImage: "plus.rectangle.on.rectangle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)

            if engine.setups.isEmpty {
                Text("لا قنوات مدمجة محفوظة بعد.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(engine.setups) { setup in
                    HStack(spacing: 8) {
                        Button {
                            if setup.videoRef == nil { videoURLText = setup.videoURL }
                            if setup.audioRef == nil { audioURLText = setup.audioURL }
                            engine.applySetup(setup)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(setup.name)
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text(mergedSubtitle(setup))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Button {
                            editingSetupId = setup.id
                            mergedName = setup.name
                            mergedVideoDelayMs = setup.effectiveVideoDelayMs
                            mergedAudioDelayMs = setup.effectiveAudioDelayMs
                            if setup.videoRef == nil { videoURLText = setup.videoURL }
                            if setup.audioRef == nil { audioURLText = setup.audioURL }
                            engine.applySetup(setup)
                            showMergedEditor = true
                        } label: {
                            Image(systemName: "pencil")
                        }
                        .buttonStyle(.bordered)
                        Button(role: .destructive) {
                            engine.deleteSetup(setup)
                        } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
            }
        }
        .cardStyle()
    }

    private func mergedSubtitle(_ setup: MatchSetup) -> String {
        let video = setup.videoRef?.channelName ?? "رابط فيديو"
        let audio = setup.useInternalAudio == true
            ? "مسار صوت داخلي (اتصال واحد)"
            : (setup.audioRef?.channelName ?? "رابط صوت")
        return "صورة: \(video) · صوت: \(audio) · تأخير الصورة \(setup.effectiveVideoDelayMs)ms · تأخير الصوت \(setup.effectiveAudioDelayMs)ms · \(offsetDescription(setup.offsetSeconds))"
    }

    /// محرر إنشاء/تعديل قناة مدمجة: اسم اختياري وتأخير كل مصدر بالملي ثانية.
    private var mergedEditorSheet: some View {
        NavigationStack {
            Form {
                Section("القناة المدمجة") {
                    TextField("الاسم (اختياري)", text: $mergedName)
                    LabeledContent("قناة الصورة",
                                   value: engine.selectedVideoRef?.channelName
                                       ?? (engine.videoName.isEmpty ? "لم تُختر" : engine.videoName))
                    LabeledContent("قناة الصوت",
                                   value: engine.useInternalAudio
                                       ? "مسار داخلي في قناة الفيديو (اتصال واحد)"
                                       : (engine.selectedAudioRef?.channelName
                                           ?? (engine.audioName.isEmpty ? "لم تُختر" : engine.audioName)))
                    LabeledContent("إزاحة المزامنة",
                                   value: "\(Int(engine.targetOffset)) ثانية (\(engine.offsetSource.title))")
                }
                Section("تأخير بدء كل مصدر") {
                    delayRow(title: "تأخير الصورة", value: $mergedVideoDelayMs)
                    delayRow(title: "تأخير الصوت", value: $mergedAudioDelayMs)
                    Text("يُطبَّق عند بدء التشغيل والمزامنة، بخطوات 100 ملي ثانية، إضافة إلى إزاحة المزامنة بالثواني.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(editingSetupId == nil ? "قناة مدمجة جديدة" : "تعديل القناة المدمجة")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") {
                        showMergedEditor = false
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        engine.videoDelayMs = mergedVideoDelayMs
                        engine.audioDelayMs = mergedAudioDelayMs
                        if engine.saveMergedChannel(id: editingSetupId, name: mergedName,
                                                    videoURL: videoURLText,
                                                    audioURL: audioURLText,
                                                    videoDelayMs: mergedVideoDelayMs,
                                                    audioDelayMs: mergedAudioDelayMs) {
                            showMergedEditor = false
                        }
                    }
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .preferredColorScheme(.dark)
    }

    private func delayRow(title: String, value: Binding<Int>) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text("\(value.wrappedValue) ms")
                .foregroundStyle(.secondary)
                .environment(\.layoutDirection, .leftToRight)
            Stepper("", value: value, in: 0...120000, step: 100)
                .labelsHidden()
        }
    }


    // MARK: - مساعدات

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.headline)
            .foregroundStyle(.white)
    }

    private func setField(_ text: String, kind: StreamKind) {
        switch kind {
        case .video: videoURLText = text
        case .audio: audioURLText = text
        }
    }

    private func loadFromField(kind: StreamKind) {
        let text = kind == .video ? videoURLText : audioURLText
        engine.load(kind: kind, urlString: text)
    }

    private func pasteAndLoad(kind: StreamKind) {
        guard let text = UIPasteboard.general.string?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            engine.statusMessage = "الحافظة فارغة. انسخ رابط البث أولاً ثم اضغط الزر."
            return
        }
        setField(text, kind: kind)
        engine.load(kind: kind, urlString: text)
    }
}

private extension View {
    func cardStyle() -> some View {
        self
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
    }
}
