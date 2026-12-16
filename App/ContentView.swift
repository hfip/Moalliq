import AVKit
import SwiftUI
import Translation
import UniformTypeIdentifiers
import UIKit

struct ContentView: View {
    @StateObject private var player = PlayerEngine()
    @StateObject private var engine = DubbingEngine()

    @State private var videoURLText = ""
    @State private var pasteText = ""
    @State private var showVideoImporter = false
    @State private var showSubtitleImporter = false
    @State private var showPasteBox = false
    @State private var isCopyingVideo = false
    @State private var statusMessage: String?
    @State private var scrubValue: Double?
    @State private var translationConfiguration: TranslationSession.Configuration?
    @AppStorage("recentVideoLinks") private var recentLinksStorage = ""
    @State private var recentLinks: [String] = []

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                playerSection
                currentCueSection
                videoSection
                subtitleSection
                if engine.language == .english && !engine.cues.isEmpty {
                    translationSection
                }
                settingsSection
                if let statusMessage {
                    Text(statusMessage)
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(16)
        }
        .background(Color.black.ignoresSafeArea())
        .onAppear {
            loadRecentLinks()
            player.onTime = { time in
                engine.handleTime(time, isPlaying: player.userIntentPlaying)
            }
            engine.onDuck = { volume in
                player.setVolume(volume)
            }
        }
        .translationTask(translationConfiguration) { session in
            await engine.translateAll(using: session)
        }
        .fileImporter(
            isPresented: $showVideoImporter,
            allowedContentTypes: [.movie, .video, .mpeg4Movie, .quickTimeMovie]
        ) { result in
            handleVideoImport(result)
        }
        .fileImporter(
            isPresented: $showSubtitleImporter,
            allowedContentTypes: subtitleTypes
        ) { result in
            handleSubtitleImport(result)
        }
    }

    private var subtitleTypes: [UTType] {
        var types: [UTType] = [.plainText, .text]
        if let srt = UTType(filenameExtension: "srt") {
            types.append(srt)
        }
        return types
    }

    // MARK: - Sections

    private var header: some View {
        VStack(spacing: 8) {
            Image(systemName: "waveform.circle.fill")
                .font(.system(size: 52))
                .foregroundStyle(.white)
            Text("صوتنا")
                .font(.largeTitle.bold())
                .foregroundStyle(.white)
            Text("صوت عربي مدبلج فوق فيلمك الأجنبي، من ملف ترجمته")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .background(
            LinearGradient(
                colors: [Color.orange, Color.pink, Color.purple],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private var playerSection: some View {
        VStack(spacing: 12) {
            if player.hasVideo {
                VideoPlayer(player: player.player)
                    .frame(height: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color.white.opacity(0.06))
                    VStack(spacing: 8) {
                        Image(systemName: "film")
                            .font(.system(size: 36))
                        Text("اختر فيديو من ملفاتك أو الصق رابطه")
                            .font(.subheadline)
                    }
                    .foregroundStyle(.secondary)
                }
                .frame(height: 220)
            }

            if !player.videoName.isEmpty {
                Text(player.videoName)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Slider(
                value: Binding(
                    get: { scrubValue ?? player.currentTime },
                    set: { scrubValue = $0 }
                ),
                in: 0...max(player.duration, 1),
                onEditingChanged: { editing in
                    if !editing, let value = scrubValue {
                        player.seek(to: value)
                        engine.resetSync()
                        scrubValue = nil
                    }
                }
            )
            .disabled(!player.hasVideo)

            HStack {
                Text(formatTime(scrubValue ?? player.currentTime))
                Spacer()
                Text(formatTime(player.duration))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)

            HStack(spacing: 28) {
                Button {
                    player.skip(by: -10)
                    engine.resetSync()
                } label: {
                    Image(systemName: "gobackward.10")
                        .font(.title2)
                }
                Button {
                    if player.userIntentPlaying {
                        player.pause()
                        engine.pauseDubbing()
                    } else {
                        player.play()
                    }
                } label: {
                    Image(systemName: player.userIntentPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 54))
                }
                Button {
                    player.skip(by: 10)
                    engine.resetSync()
                } label: {
                    Image(systemName: "goforward.10")
                        .font(.title2)
                }
            }
            .disabled(!player.hasVideo)

            Picker("سرعة التشغيل", selection: Binding(
                get: { player.playbackRate },
                set: { player.setRate($0) }
            )) {
                Text("0.75×").tag(Float(0.75))
                Text("1×").tag(Float(1.0))
                Text("1.25×").tag(Float(1.25))
            }
            .pickerStyle(.segmented)
        }
        .cardStyle()
    }

    private var currentCueSection: some View {
        VStack(spacing: 6) {
            Text("السطر الحالي")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(engine.currentDisplayText ?? "—")
                .font(.title3.bold())
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 56)
        }
        .cardStyle()
    }

    private var videoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("١ — الفيديو")
            Button {
                showVideoImporter = true
            } label: {
                Label(isCopyingVideo ? "جارٍ نسخ الفيديو…" : "اختر فيديو من Files",
                      systemImage: "folder")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(isCopyingVideo)

            HStack {
                TextField("أو الصق رابط فيديو مباشر MP4 / HLS", text: $videoURLText)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .environment(\.layoutDirection, .leftToRight)
                Button("تحميل") {
                    loadVideoFromURLText()
                }
                .buttonStyle(.bordered)
            }

            Button {
                pasteFromClipboard()
            } label: {
                Label("الصق الرابط من الحافظة وشغّله", systemImage: "doc.on.clipboard")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            if !recentLinks.isEmpty {
                HStack {
                    Text("آخر الروابط")
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                    Spacer()
                    Button("مسح الكل") {
                        recentLinks = []
                        saveRecentLinks()
                    }
                    .font(.footnote)
                }
                ForEach(recentLinks, id: \.self) { link in
                    HStack(spacing: 8) {
                        Button {
                            videoURLText = link
                            loadVideoFromURLText()
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(recentLinkTitle(link))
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
                            recentLinks.removeAll { $0 == link }
                            saveRecentLinks()
                        } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
            }
        }
        .cardStyle()
    }

    private var subtitleSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("٢ — ملف الترجمة SRT")

            Picker("لغة الترجمة", selection: $engine.language) {
                ForEach(SubtitleLanguage.allCases) { language in
                    Text(language.title).tag(language)
                }
            }
            .pickerStyle(.segmented)

            Button {
                showSubtitleImporter = true
            } label: {
                Label("اختر ملف SRT من Files", systemImage: "doc.text")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)

            HStack {
                Button("الصق نص SRT") {
                    showPasteBox.toggle()
                }
                .buttonStyle(.bordered)
                Button("جرّب بنص تجريبي") {
                    loadSubtitleText(demoSRT, name: "نص تجريبي إنجليزي")
                    engine.language = .english
                    statusMessage = "تم تحميل النص التجريبي. اختر أي فيديو عندك ثم ترجم الأسطر وشغّل."
                }
                .buttonStyle(.bordered)
            }

            if showPasteBox {
                TextEditor(text: $pasteText)
                    .frame(height: 140)
                    .environment(\.layoutDirection, .leftToRight)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.secondary.opacity(0.4))
                    )
                Button("استخدم النص الملصق") {
                    loadSubtitleText(pasteText, name: "نص ملصق")
                }
                .buttonStyle(.borderedProminent)
                .disabled(pasteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if !engine.cues.isEmpty {
                Text("\(engine.subtitleName): \(engine.cues.count) سطراً، آخر سطر عند \(formatTime(engine.cues.last?.end ?? 0))")
                    .font(.footnote)
                    .foregroundStyle(.green)
            }
            if engine.language == .arabic {
                Text("الترجمة العربية تُنطق مباشرة دون ترجمة.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .cardStyle()
    }

    private var translationSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("٣ — ترجمة الأسطر للعربية على الجهاز")

            if engine.isTranslating {
                ProgressView(
                    value: Double(engine.translatedCount),
                    total: Double(max(engine.translatedTotal, 1))
                )
                Text("تُرجمت \(engine.translatedCount) من \(engine.translatedTotal) سطراً…")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("إيقاف الترجمة", role: .destructive) {
                    engine.cancelTranslation()
                }
                .buttonStyle(.bordered)
            } else {
                Button {
                    triggerTranslation()
                } label: {
                    Label(
                        engine.translatedCount > 0
                            ? "أكمل الترجمة (\(engine.translatedCount)/\(engine.translatedTotal))"
                            : "ترجم الأسطر",
                        systemImage: "character.bubble"
                    )
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                if engine.translatedCount == engine.translatedTotal, engine.translatedTotal > 0 {
                    Text("اكتملت ترجمة كل الأسطر. شغّل الفيديو واستمع للدبلجة.")
                        .font(.footnote)
                        .foregroundStyle(.green)
                }
            }

            if let error = engine.translationError {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
            Text("الترجمة تتم على جهازك بإطار Apple Translation، وقد يطلب النظام تنزيل حزمة اللغة العربية مرة واحدة.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .cardStyle()
    }

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("إعدادات الدبلجة")

            Toggle("الدبلجة الصوتية", isOn: $engine.dubbingEnabled)
            Text("إيقافها يبقي الترجمة المرئية أسفل المشغّل دون صوت.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Picker("محرك الصوت", selection: $engine.voiceEngine) {
                ForEach(VoiceEngine.allCases) { voiceEngine in
                    Text(voiceEngine.title).tag(voiceEngine)
                }
            }
            .pickerStyle(.segmented)

            if engine.voiceEngine == .piper {
                if engine.piperModelAvailable {
                    Text("نموذج Piper العربي مضمّن في التطبيق ويعمل دون إنترنت.")
                        .font(.footnote)
                        .foregroundStyle(.green)
                } else {
                    Text("نموذج Piper غير موجود في هذه النسخة، وسيُستخدم صوت النظام.")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }

                if engine.isGeneratingVoice {
                    ProgressView(
                        value: Double(engine.generatedCount),
                        total: Double(max(engine.generationTotal, 1))
                    )
                    Text("وُلّد صوت \(engine.generatedCount) من \(engine.generationTotal) سطراً…")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button("إيقاف التوليد", role: .destructive) {
                        engine.cancelVoiceGeneration()
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button {
                        Task { await engine.generateAllVoice() }
                    } label: {
                        Label(
                            engine.generatedCount > 0
                                ? "أكمل توليد الصوت العربي (\(engine.generatedCount)/\(engine.generationTotal))"
                                : "توليد الصوت العربي",
                            systemImage: "waveform"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(engine.cues.isEmpty || !engine.piperModelAvailable)
                    if engine.generationTotal > 0,
                       engine.generatedCount == engine.generationTotal {
                        Text("اكتمل توليد صوت كل الأسطر. شغّل الفيديو واستمع للدبلجة.")
                            .font(.footnote)
                            .foregroundStyle(.green)
                    }
                }
                Text("أول توليد لفيلم كامل قد يستغرق دقائق ويحدث مرة واحدة، ثم يُحفظ الصوت على الجهاز ويُعاد استخدامه. الأسطر غير المولّدة تُنطق بصوت النظام.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if let voiceError = engine.voiceError {
                Text(voiceError)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            settingSlider(
                title: "صوت الفيلم أثناء الدبلجة: \(Int(engine.duckLevel * 100))٪",
                value: $engine.duckLevel,
                range: 0...0.5
            )
            settingSlider(
                title: "سرعة الصوت العربي",
                value: $engine.speechRate,
                range: 0.35...0.65
            )
            settingSlider(
                title: "طبقة الصوت",
                value: $engine.pitch,
                range: 0.8...1.2
            )

            Button {
                engine.speakTest()
            } label: {
                Label("اختبار الصوت", systemImage: "speaker.wave.2")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .cardStyle()
    }

    // MARK: - Helpers

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.headline)
    }

    private func settingSlider(title: String, value: Binding<Double>,
                               range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline)
            Slider(value: value, in: range)
        }
    }

    private func triggerTranslation() {
        if translationConfiguration == nil {
            translationConfiguration = TranslationSession.Configuration(
                source: Locale.Language(identifier: "en"),
                target: Locale.Language(identifier: "ar")
            )
        } else {
            translationConfiguration?.invalidate()
        }
    }

    private func loadVideoFromURLText() {
        let trimmed = videoURLText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            statusMessage = "الرابط غير صالح. الصق رابط فيديو مباشر يبدأ بـ http أو https."
            return
        }
        engine.resetSync()
        player.load(url: url, name: url.lastPathComponent.isEmpty ? trimmed : url.lastPathComponent)
        statusMessage = nil
        rememberLink(trimmed)
    }

    private func pasteFromClipboard() {
        guard let text = UIPasteboard.general.string?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            statusMessage = "الحافظة فارغة. انسخ رابط الفيديو أولاً ثم اضغط الزر."
            return
        }
        videoURLText = text
        loadVideoFromURLText()
    }

    private func rememberLink(_ link: String) {
        recentLinks.removeAll { $0 == link }
        recentLinks.insert(link, at: 0)
        recentLinks = Array(recentLinks.prefix(10))
        saveRecentLinks()
    }

    private func loadRecentLinks() {
        guard let data = recentLinksStorage.data(using: .utf8),
              let links = try? JSONDecoder().decode([String].self, from: data) else {
            return
        }
        recentLinks = links
    }

    private func saveRecentLinks() {
        if let data = try? JSONEncoder().encode(recentLinks),
           let text = String(data: data, encoding: .utf8) {
            recentLinksStorage = text
        }
    }

    private func recentLinkTitle(_ link: String) -> String {
        guard let url = URL(string: link) else { return link }
        let name = url.lastPathComponent.removingPercentEncoding ?? url.lastPathComponent
        return name.isEmpty ? (url.host ?? link) : name
    }

    private func loadSubtitleText(_ text: String, name: String) {
        let cues = SubtitleParser.parse(text)
        guard !cues.isEmpty else {
            statusMessage = "لم أجد أسطر ترجمة صالحة. تأكد أن الملف بصيغة SRT وفيه توقيتات."
            return
        }
        engine.setCues(cues, name: name)
        statusMessage = nil
    }

    private func handleVideoImport(_ result: Result<URL, Error>) {
        guard case .success(let source) = result else {
            if case .failure(let error) = result {
                statusMessage = "تعذّر اختيار الفيديو: \(error.localizedDescription)"
            }
            return
        }
        isCopyingVideo = true
        statusMessage = nil
        let accessing = source.startAccessingSecurityScopedResource()
        Task {
            let copied = await Task.detached(priority: .userInitiated) { () -> URL? in
                let destination = FileManager.default.temporaryDirectory
                    .appendingPathComponent("sawtna-\(UUID().uuidString)-\(source.lastPathComponent)")
                do {
                    try FileManager.default.copyItem(at: source, to: destination)
                    return destination
                } catch {
                    return nil
                }
            }.value
            if accessing {
                source.stopAccessingSecurityScopedResource()
            }
            isCopyingVideo = false
            if let copied {
                engine.resetSync()
                player.load(url: copied, name: source.lastPathComponent)
            } else {
                statusMessage = "تعذّر نسخ ملف الفيديو. جرّب ملفاً آخر أو رابطاً مباشراً."
            }
        }
    }

    private func handleSubtitleImport(_ result: Result<URL, Error>) {
        guard case .success(let source) = result else {
            if case .failure(let error) = result {
                statusMessage = "تعذّر اختيار ملف الترجمة: \(error.localizedDescription)"
            }
            return
        }
        let accessing = source.startAccessingSecurityScopedResource()
        defer {
            if accessing {
                source.stopAccessingSecurityScopedResource()
            }
        }
        guard let data = try? Data(contentsOf: source),
              let text = SubtitleParser.decode(data) else {
            statusMessage = "تعذّرت قراءة ملف الترجمة أو ترميزه غير مدعوم."
            return
        }
        loadSubtitleText(text, name: source.lastPathComponent)
    }
}

private extension View {
    func cardStyle() -> some View {
        self
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}
