import AVKit
import SwiftUI
import UIKit

/// واجهة «معلّق»: مزامنة قناة فيديو مباشرة مع صوت تعليق عربي منفصل.
/// كل الروابط يدخلها المستخدم بنفسه؛ لا قنوات مدمجة في التطبيق.
struct ContentView: View {
    @StateObject private var engine = MatchEngine()

    @State private var videoURLText = ""
    @State private var audioURLText = ""
    @State private var playlistURLText = ""
    @State private var playlistKind: StreamKind = .video
    @State private var channelSearch = ""
    @State private var setupName = ""
    @State private var sliderOffset: Double = 0
    @State private var isEditingOffset = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                playerCard
                controlsCard
                howToCard
                streamCard(kind: .video)
                streamCard(kind: .audio)
                syncCard
                playlistCard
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

    private var howToCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("طريقة الاستخدام")
            Text("١ — ضع رابط قناة الفيديو المباشر (m3u8) ورابط صوت التعليق العربي، أو حمّلهما من قائمة M3U خاصة بك.")
            Text("٢ — اضغط «تشغيل المباراة»؛ صوت القناة الأصلي مكتوم افتراضياً وتسمع التعليق العربي.")
            Text("٣ — إن سبق التعليقُ الصورة أو تأخر عنها، قدّم أو أخّر من بطاقة المزامنة حتى يتطابقا.")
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
            Text("الإزاحة الحالية: \(Int(engine.targetOffset)) ثانية (من ‎-120‎ إلى ‎+120‎)")
                .font(.footnote)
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

    // MARK: - القوائم والقنوات

    private var filteredChannels: [Channel] {
        let query = channelSearch.trimmingCharacters(in: .whitespaces)
        let all = engine.channels
        guard !query.isEmpty else { return Array(all.prefix(200)) }
        return Array(all.filter {
            $0.name.localizedCaseInsensitiveContains(query)
                || ($0.group?.localizedCaseInsensitiveContains(query) ?? false)
        }.prefix(200))
    }

    private var playlistCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("قائمة قنوات M3U")

            Picker("نوع القائمة", selection: $playlistKind) {
                ForEach(StreamKind.allCases) { kind in
                    Text(kind.title).tag(kind)
                }
            }
            .pickerStyle(.segmented)

            HStack {
                TextField("رابط قائمة M3U", text: $playlistURLText)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .environment(\.layoutDirection, .leftToRight)

                Button {
                    if let text = UIPasteboard.general.string {
                        playlistURLText = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                } label: {
                    Image(systemName: "doc.on.clipboard")
                }
                .buttonStyle(.bordered)
            }

            Button {
                engine.loadPlaylist(urlString: playlistURLText, kind: playlistKind)
            } label: {
                if engine.isLoadingPlaylist {
                    HStack {
                        ProgressView()
                        Text("جارٍ تحميل القائمة…")
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    Label("تحميل القائمة", systemImage: "list.bullet")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(engine.isLoadingPlaylist)

            if let message = engine.playlistMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if !engine.channels.isEmpty {
                TextField("ابحث في القنوات", text: $channelSearch)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()

                ForEach(filteredChannels) { channel in
                    Button {
                        setField(channel.url, kind: engine.playlistKind)
                        engine.load(kind: engine.playlistKind, urlString: channel.url, name: channel.name)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: engine.playlistKind == .video ? "tv" : "speaker.wave.2")
                                .foregroundStyle(.secondary)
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
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
        .cardStyle()
    }

    // MARK: - الإعدادات المحفوظة

    private var setupsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("إعدادات مباريات محفوظة")

            HStack {
                TextField("اسم الإعداد، مثل: الدوري الإنجليزي", text: $setupName)
                    .textFieldStyle(.roundedBorder)
                Button("حفظ") {
                    if engine.saveSetup(name: setupName, videoURL: videoURLText, audioURL: audioURLText) {
                        setupName = ""
                    }
                }
                .buttonStyle(.bordered)
            }
            Text("يحفظ رابطي الفيديو والصوت وإزاحة المزامنة الحالية على جهازك فقط، لاستعادتها بضغطة قبل المباراة.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if engine.setups.isEmpty {
                Text("لا إعدادات محفوظة بعد.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(engine.setups) { setup in
                    HStack(spacing: 8) {
                        Button {
                            videoURLText = setup.videoURL
                            audioURLText = setup.audioURL
                            engine.applySetup(setup)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(setup.name)
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text(offsetDescription(setup.offsetSeconds))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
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

    private var footerNote: some View {
        Text("«معلّق» لا يحتوي أي قنوات أو روابط مدمجة؛ كل البثوث من روابط تدخلها بنفسك.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .center)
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
