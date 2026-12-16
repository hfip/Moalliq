import SwiftUI

extension ContentView {
    var setupsCard: some View {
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
                            selectedTab = .player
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

    func mergedSubtitle(_ setup: MatchSetup) -> String {
        let videoName = setup.videoRef?.channelName ?? "رابط فيديو"
        let videoSource = engine.sourceName(forSourceId: setup.videoRef?.sourceId)
        let video = videoSource.map { "\(videoName) (من \($0))" } ?? videoName
        let audioName = setup.audioRef?.channelName ?? "رابط صوت"
        let audioSource = engine.sourceName(forSourceId: setup.audioRef?.sourceId)
        let audio = setup.useInternalAudio == true
            ? "مسار صوت داخلي (اتصال واحد)"
            : (audioSource.map { "\(audioName) (من \($0))" } ?? audioName)
        return "صورة: \(video) · صوت: \(audio) · تأخير الصورة \(setup.effectiveVideoDelayMs)ms · تأخير الصوت \(setup.effectiveAudioDelayMs)ms · \(offsetDescription(setup.offsetSeconds))"
    }

    /// محرر إنشاء/تعديل قناة مدمجة: اسم اختياري وتأخير كل مصدر بالملي ثانية.
    var mergedEditorSheet: some View {
        NavigationStack {
            Form {
                Section("القناة المدمجة") {
                    TextField("الاسم (اختياري)", text: $mergedName)
                    LabeledContent("قناة الصورة",
                                   value: "\(engine.selectedVideoRef?.channelName ?? (engine.videoName.isEmpty ? "لم تُختر" : engine.videoName)) — من \(engine.selectionSourceName(kind: .video))")
                    LabeledContent("قناة الصوت",
                                   value: engine.useInternalAudio
                                       ? "مسار داخلي في قناة الفيديو (اتصال واحد)"
                                       : "\(engine.selectedAudioRef?.channelName ?? (engine.audioName.isEmpty ? "لم تُختر" : engine.audioName)) — من \(engine.selectionSourceName(kind: .audio))")
                    LabeledContent("إزاحة المزامنة",
                                   value: "\(safeRoundedInt(engine.targetOffset, limit: 120)) ثانية (\(engine.offsetSource.title))")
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

    func delayRow(title: String, value: Binding<Int>) -> some View {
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


}
