import SwiftUI
import UIKit

extension ContentView {
    var sourcesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("مصادر القنوات")

            VStack(alignment: .leading, spacing: 6) {
                Text("اشتراكان: صورة + صوت")
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                Text("إن كان اشتراكك يدعم بثاً واحداً، أضف اشتراكاً ثانياً: عيّن الأول مصدر الصورة الافتراضي والثاني مصدر الصوت الافتراضي. عندها تختار الصورة من اشتراك والتعليق من الاشتراك الثاني، فيُحسب اتصال واحد في كل اشتراك، بلا تحذير ولا حظر.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !engine.sources.isEmpty {
                    Picker("مصدر الصورة الافتراضي", selection: Binding(
                        get: { engine.defaultVideoSource?.id },
                        set: { engine.setDefaultSource($0, kind: .video) }
                    )) {
                        ForEach(engine.sources) { source in
                            Text(source.name).tag(Optional(source.id))
                        }
                    }
                    .pickerStyle(.menu)
                    Picker("مصدر الصوت الافتراضي", selection: Binding(
                        get: { engine.defaultAudioSource?.id },
                        set: { engine.setDefaultSource($0, kind: .audio) }
                    )) {
                        ForEach(engine.sources) { source in
                            Text(source.name).tag(Optional(source.id))
                        }
                    }
                    .pickerStyle(.menu)
                    if engine.sources.count >= 2,
                       engine.defaultVideoSource?.id == engine.defaultAudioSource?.id {
                        Text("تنبيه: مصدرا الصورة والصوت الافتراضيان هما المصدر نفسه؛ عيّن مصدراً مختلفاً للصوت لحل حد البث الواحد.")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
            }
            .padding(10)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))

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
                                if let role = engine.sourceRoleText(source) {
                                    Text(role)
                                        .font(.caption2.bold())
                                        .foregroundStyle(.green)
                                        .lineLimit(1)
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

    func sourceSubtitle(_ source: IPTVSource) -> String {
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

    /// مصدر ملف خارجي من الجوال كما في لقطة المستخدم: استيراد ملف
    /// M3U فيحفظ التطبيق كل صوتياته تلقائياً في «صوتياتي المحفوظة»
    /// بعدّاد حي، مع بديل لصق المحتوى إن تعذر منتقي الملفات.
    var audioFilesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("مصدر ملف خارجي من الجوال")
            Text("اختر ملف صوتيات وسيحفظ التطبيق كل الصوتيات اللي داخله تلقائياً في «صوتياتي المحفوظة»، دون ما يطلب منك اختيار واحد وقت الاستيراد. بعدها وقت ما تبغى تختار صوت التعليق تختار منها. وملف M3U للقنوات يصبح مصدر قنوات محفوظاً من قسم المصادر.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("تنبيه خصوصية: روابط ملفات الصوتيات قد تحمل رموز وصول، فلا تشاركها. لا تُعرض كاملة في الواجهة، وتُحفظ محلياً فقط.")
                .font(.caption2)
                .foregroundStyle(.orange)

            HStack(spacing: 8) {
                Button {
                    openAudioFileImporter(fromSwitchSheet: false)
                } label: {
                    if engine.isImportingAudioFile {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("جارٍ قراءة الملف…")
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        Label("استيراد ملف M3U", systemImage: "folder.badge.plus")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(engine.isImportingAudioFile)

                Button {
                    engine.saveAllAudioLibraries()
                } label: {
                    Label("حفظ كل صوتيات ملف", systemImage: "tray.and.arrow.down.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(engine.isImportingAudioFile)
            }

            Button {
                showSavedAudioVoices = true
            } label: {
                Label("صوتياتي المحفوظة (\(engine.savedAudioVoicesCount) صوتاً)",
                      systemImage: "waveform")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(MoalliqTheme.pink)

            Button {
                openPasteAudioContent(fromSwitchSheet: false)
            } label: {
                Label("لصق محتوى الملف بدل رفعه", systemImage: "doc.on.clipboard")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            Text("إن لم يفتح منتقي الملفات أو لم يظهر ملفك فيه، انسخ محتوى ملف M3U والصقه هنا فيقرأه التطبيق ويحفظ كل صوتياته.")
                .font(.caption2)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                TextField("رابط ملف صوتيات أو رابط صوت مفرد", text: $audioFileLinkText)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .environment(\.layoutDirection, .leftToRight)
                Button("استيراد") {
                    engine.importAudioLink(audioFileLinkText)
                    audioFileLinkText = ""
                }
                .buttonStyle(.borderedProminent)
                .disabled(engine.isImportingAudioFile
                          || audioFileLinkText.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Text("الرابط قد يكون قائمة M3U/M3U8 فيها أصوات كثيرة، أو رابط صوت مفرد بلا امتداد؛ يقبله التطبيق صوتاً واحداً ويطبّق توكنك عليه.")
                .font(.caption2)
                .foregroundStyle(.secondary)

            audioTokenField

            if engine.audioLibraries.isEmpty {
                Text("لا مكتبات صوتيات محفوظة بعد.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(engine.audioLibraries) { library in
                    HStack(spacing: 8) {
                        Image(systemName: library.origin == .file
                              ? "folder.fill" : "link")
                            .foregroundStyle(MoalliqTheme.pink)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(library.name)
                                .font(.subheadline.bold())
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
                    .padding(10)
                    .background(Color.white.opacity(0.05),
                                in: RoundedRectangle(cornerRadius: 12))
                }
            }

            if let message = engine.audioFileMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                copyProblemLogButton
            }
        }
        .cardStyle()
    }

    /// بطاقة مستقلة كسولة: لا تُقرأ ملفات السجل ولا يُبنى نص
    /// المشاركة عند إقلاع التطبيق أو بناء تبويب الإعدادات.
    var problemLogCard: some View {
        ProblemLogCardView()
    }

    /// مربع توكن الصوتيات: كل مستخدم يضع توكنه الخاص، يُحفظ في
    /// Keychain فقط مقنّعاً، ولا تُعرض قيمته بعد حفظه أبداً. يُطبَّق
    /// على روابط ملفات الصوتيات عند جلبها وتشغيل أصواتها فقط.
    var audioTokenField: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("توكن ملفات الصوتيات")
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                Spacer()
                if engine.hasAudioToken {
                    StatusBadge(title: "توكن محفوظ",
                                systemImage: "checkmark.shield.fill",
                                color: .green)
                }
            }
            Text("ضع توكنك الخاص هنا إن كانت روابط ملفات صوتياتك تحتاجه؛ سيُضاف للرابط كمعامل \(engine.audioTokenParameterName)= أو تُستبدل قيمته القديمة بتوكنك، فيقرأه الخادم وتعمل الأصوات. يُحفظ في Keychain فقط ولا يظهر بعد حفظه، ولا يُطبَّق على اشتراكاتك أو قناة الصورة. لا تشارك توكنك مع أحد.")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                SecureField(engine.hasAudioToken
                            ? "توكن جديد لاستبدال المحفوظ"
                            : "الصق توكنك الخاص",
                            text: $audioTokenText)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .environment(\.layoutDirection, .leftToRight)
                Button("حفظ التوكن") {
                    engine.saveAudioToken(audioTokenText)
                    audioTokenText = ""
                }
                .buttonStyle(.borderedProminent)
                .disabled(audioTokenText
                    .trimmingCharacters(in: .whitespaces).isEmpty)
                if engine.hasAudioToken {
                    Button(role: .destructive) {
                        engine.deleteAudioToken()
                        audioTokenText = ""
                    } label: {
                        Image(systemName: "trash")
                    }
                    .accessibilityLabel("حذف التوكن المحفوظ")
                }
            }

            HStack(spacing: 8) {
                Text("اسم معامل التوكن")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField(engine.audioTokenParameterName,
                          text: $audioTokenParameterText)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .environment(\.layoutDirection, .leftToRight)
                    .frame(maxWidth: 140)
                Button("تطبيق الاسم") {
                    engine.setAudioTokenParameterName(audioTokenParameterText)
                    audioTokenParameterText = ""
                }
                .buttonStyle(.bordered)
                .disabled(audioTokenParameterText
                    .trimmingCharacters(in: .whitespaces).isEmpty)
                Spacer()
            }
            Text("اتركه token إلا إن كان مصدر ملفاتك يستخدم اسم معامل آخر.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
    }

    var footerNote: some View {
        Text("كل المصادر والروابط منك؛ لا اشتراكات أو قنوات مدمجة في «معلّق».")
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    var howToCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("طريقة الاستخدام")
            Text("١ — أضف مصدر قنواتك: اشتراك IPTV (Xtream) أو قائمة M3U باسم، ويمكنك إضافة مصادر متعددة.")
            Text("٢ — من قائمة القنوات اختر القناة الأجنبية بزر «صورة» وقناة التعليق العربي بزر «صوت»، ولو من مصدرين مختلفين.")
            Text("٣ — إن كان حد اشتراكك اتصالاً واحداً: أضف اشتراكاً ثانياً وعيّنه «مصدر الصوت الافتراضي» من قسم المصادر، فتأتي الصورة من اشتراك والتعليق من الثاني، اتصال واحد في كل اشتراك. أو جرّب مسار الصوت العربي داخل قناة الفيديو من بطاقة «الاتصال والصوت الداخلي»؛ قناتان من الاشتراك نفسه قد تُحسبان اتصالين.")
            Text("٤ — اضغط «تشغيل المباراة» ثم «مزامنة تلقائية» للصوت الخارجي؛ وإن سبق التعليق الصورة أو تأخر، اضبط يدوياً حتى يتطابقا. الصوت الداخلي لا يحتاج مزامنة.")
            Text("٥ — احفظ اختيارك «قناة مدمجة» باسم اختياري مع تأخير بدء كل مصدر، لاستعادتها بضغطة قبل كل مباراة.")
            Text("٦ — أو من «مباريات اليوم»: حمّل دليل اشتراكك، افتح المباراة، واختر قناة الصورة وقناة الصوت من القنوات الناقلة بأرقامها.")
            Text("٧ — أثناء تشغيل الصورة من الاشتراك الأول اضغط «تبديل الصوت»: تظهر اشتراكاتك أولاً، اختر الاشتراك الثاني فتظهر قنواته، وابحث بالاسم أو رقم القناة ثم اضغط «صوت»؛ تُضاف القناة صوتاً فقط دون إيقاف الصورة.")
            Text("٨ — أو من «مصدر ملف خارجي من الجوال» في الإعدادات أو ورقة «تبديل الصوت» استورد ملف M3U من جهازك، فيحفظ التطبيق كل صوتياته تلقائياً في «صوتياتي المحفوظة» بعدّادها، أو الصق محتوى الملف إن تعذر المنتقي، أو الصق رابط ملف صوتيات. ابحث بالاسم أو الرقم واختر صوتاً للتعليق فقط. وإن احتاجت روابط ملفاتك توكناً، ضع توكنك الخاص في مربع التوكن هناك؛ يُحفظ في Keychain ويُطبَّق على روابط الصوتيات فقط، ولا تشاركه.")
            Text("٩ — إن فشل صوت ملف مستورد أو قناة صورة في مشغّل آبل، بدّل محرك ذلك الطرف إلى VLC من إعدادات التشغيل؛ لكل طرف محركه المستقل.")
            Text("١٠ — إن واجهت أي خطأ، افتح «سجل المشاكل» في الإعدادات وانسخ السجل وأرسله؛ هو منقّح بلا كلمات مرور أو توكنات أو روابط كاملة.")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .cardStyle()
    }
}

/// بطاقة إعدادات التشغيل بنية مستقلة مرتبطة بالمحرك مباشرة،
/// فلا يتسلسل نوع منتقيي المحركين وبقية عناصرها في نوع صفحة
/// الإعدادات أو جذر التبويبات.
struct PlaybackSettingsCardView: View {
    @ObservedObject var engine: MatchEngine

    // MARK: - إعدادات التشغيل

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("التشغيل")

            VStack(alignment: .leading, spacing: 8) {
                Text("محركا التشغيل")
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                Text("محرك مستقل للصورة وآخر للصوت. الافتراضي مشغّل آبل للاثنين. اختر VLC للصوت إن فشلت أصوات ملف مستورد في مشغّل آبل، وللصورة إن كانت القناة بصيغة لا يقرأها. صورة داخل صورة ومسارات الصوت الداخلية مع مشغّل آبل للصورة فقط.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                AnyView(EngineChoiceBoxView(
                    title: "محرك الصورة",
                    systemImage: "tv",
                    selected: engine.videoEngineKind
                ) { kind in
                    engine.setEngineKind(kind, for: .video)
                })
                AnyView(EngineChoiceBoxView(
                    title: "محرك الصوت",
                    systemImage: "speaker.wave.2.fill",
                    selected: engine.audioEngineKind
                ) { kind in
                    engine.setEngineKind(kind, for: .audio)
                })
                Text("تغيير المحرك أثناء التشغيل يعيد تحميل ذلك الطرف فقط. المزامنة اليدوية تعمل مع المحركين؛ المزامنة التلقائية بتوقيت البث تقريبية أكثر مع VLC لأن تأخير بدئه يختلف.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(10)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))

            Toggle(isOn: $engine.singleConnectionMode) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("وضع الاتصال الواحد")
                        .foregroundStyle(.white)
                    Text("منع فتح بث ثانٍ من مصدر حدّه 1 دون تأكيدك الصريح، حتى لا يُحسب عليك اتصالان.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Toggle(isOn: $engine.autoRecheckEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("إعادة فحص المزامنة التلقائية")
                        .foregroundStyle(.white)
                    Text("فحص انحراف المزامنة كل دقيقة وتصحيحه إن تجاوز ثانيتين.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Toggle(isOn: $engine.showAllProgrammes) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("إظهار كل برامج اليوم")
                        .foregroundStyle(.white)
                    Text("في تبويب المباريات: كل برامج الدليل، لا الأحداث الرياضية المرجحة فقط.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Divider().overlay(Color.white.opacity(0.12))

            volumeSettingRow(title: "مستوى صوت القناة الافتراضي",
                             value: Binding(
                                 get: { engine.isOriginalMuted ? 0 : engine.originalVolume },
                                 set: { engine.setOriginalVolume($0) }
                             ),
                             note: "صوت القناة الأصلي؛ صفر يعني مكتوماً. التحكم الأساسي في بطاقة «صوت القناة الأصلي» بصفحة المشغّل.")
            volumeSettingRow(title: "مستوى صوت التعليق الافتراضي",
                             value: $engine.commentaryVolume,
                             note: "مستوى صوت التعليق العربي والمسار الصوتي الداخلي.")
            Text("تُحفظ هذه المستويات وتُطبَّق فوراً وعند كل تشغيل جديد.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .cardStyle()
    }

    func volumeSettingRow(title: String, value: Binding<Double>, note: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(.white)
                Spacer()
                Text("\(safeRoundedInt(value.wrappedValue * 100, limit: 100))٪")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: 0...1)
            Text(note)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }


    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.headline)
            .foregroundStyle(.white)
    }
}

/// خانة اختيار محرك واحدة: عنوان واضح وخياران كبيران، المختار
/// مبرز بالتدرج وعلامة صح. بنية مستقلة حتى لا يعمق نوع الإعدادات.
struct EngineChoiceBoxView: View {
    let title: String
    let systemImage: String
    let selected: PlaybackEngineKind
    let onSelect: (PlaybackEngineKind) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.bold())
                .foregroundStyle(.white)
            HStack(spacing: 10) {
                ForEach(PlaybackEngineKind.allCases) { kind in
                    AnyView(engineOption(kind))
                }
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.05),
                    in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    private func engineOption(_ kind: PlaybackEngineKind) -> some View {
        let isSelected = kind == selected
        return Button {
            onSelect(kind)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isSelected
                      ? "checkmark.circle.fill" : "circle")
                Text(kind.title)
                    .font(.subheadline.bold())
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .foregroundStyle(isSelected ? Color.white : Color.secondary)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(MoalliqTheme.accentGradient)
                } else {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.white.opacity(0.06))
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isSelected
                            ? Color.white.opacity(0.35)
                            : Color.white.opacity(0.10),
                            lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title): \(kind.title)")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

extension ContentView {
    // MARK: - البيانات

    var dataSettingsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("البيانات")
            Text("بياناتك على هذا الجهاز وتُزامَن عبر iCloud إن فعّلتها، وكلمات مرور الاشتراكات في Keychain فقط.")
                .font(.caption)
                .foregroundStyle(.secondary)

            dataRow(title: "مسح آخر الروابط",
                    detail: "\(engine.recentVideoLinks.count + engine.recentAudioLinks.count) رابطاً محفوظاً",
                    systemImage: "link.badge.plus") {
                confirmClearRecents = true
            }
            dataRow(title: "مسح المفضلة والمؤخراً",
                    detail: "\(engine.favoriteChannels.count) مفضلة · \(engine.recentChannels.count) حديثة",
                    systemImage: "star.slash") {
                confirmClearFavorites = true
            }
            dataRow(title: "حذف القنوات المدمجة",
                    detail: "\(engine.setups.count) قناة مدمجة محفوظة",
                    systemImage: "rectangle.stack.badge.minus") {
                confirmDeleteMerged = true
            }
        }
        .cardStyle()
    }

    func dataRow(title: String, detail: String, systemImage: String,
                 action: @escaping () -> Void) -> some View {
        Button(role: .destructive, action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .foregroundStyle(.white)
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.left")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(10)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    // MARK: - حول التطبيق

    var aboutCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("حول التطبيق")

            HStack(spacing: 12) {
                Image(systemName: "sportscourt.fill")
                    .font(.largeTitle)
                    .foregroundStyle(MoalliqTheme.accentGradient)
                VStack(alignment: .leading, spacing: 2) {
                    Text("معلّق · Moalliq")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("الإصدار \(appVersion)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                StatusBadge(title: "قيد التطوير", systemImage: "hammer.fill",
                            color: MoalliqTheme.orange)
            }

            Text("مشغّل مباريات يزامن قناة فيديو مباشرة مع صوت تعليق عربي منفصل: اختر المباراة من دليل اشتراكك أو قناتيك يدوياً، وزامن الصوت تلقائياً أو يدوياً، مع حماية اشتراك الاتصال الواحد.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Text("يستخدم التطبيق MobileVLCKit من VideoLAN بموجب رخصة LGPLv2.1 أو أحدث عند اختيار محرك VLC؛ مصدر المشروع متاح في مستودعه.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("هذا المشروع قيد التطوير؛ المزايا والواجهة قد تتغير، وبعض الخصائص لم تُختبر بعد على جميع المزوّدين والأجهزة. لا اشتراكات أو قنوات مدمجة في التطبيق، وكل المصادر منك.")
                .font(.footnote)
                .foregroundStyle(.orange)
        }
        .cardStyle()
    }

    var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        switch (version, build) {
        case let (version?, build?): return "\(version) (\(build))"
        case let (version?, nil): return version
        default: return "3.3.2"
        }
    }
}

/// بطاقة سجل المشاكل المستقلة: مراقبة السجل وقراءته عند ظهور
/// البطاقة فقط، ونص المشاركة عند الضغط فقط. لا شيء منها في إقلاع
/// التطبيق، فلا يمنع سجل تالف أو مشاركة مبكرة فتح «معلّق».
struct ProblemLogCardView: View {
    @ObservedObject var problemLog = ProblemLog.shared
    @State var problemLogCopied = false
    @State var confirmClear = false
    @State var shareItem: ProblemLogShareItem?

/// سجل المشاكل: أحداث محلية منقّحة بلا كلمات مرور أو توكنات أو
/// روابط كاملة، ينسخها المستخدم ويرسلها عند أي خطأ.
var body: some View {
    VStack(alignment: .leading, spacing: 12) {
        Text("سجل المشاكل").font(.headline).foregroundStyle(.white)
        Text("سجل محلي منقّح لأحداث الاستيراد والتشغيل وتبديل الصوت والمزامنة، بلا كلمات مرور ولا توكنات ولا روابط كاملة؛ المضيف فقط عند الحاجة. إن واجهت خطأ انسخ السجل وأرسله كما هو.")
            .font(.caption)
            .foregroundStyle(.secondary)

        HStack(spacing: 8) {
            Button {
                UIPasteboard.general.string = ProblemLog.shared.copyText()
                problemLogCopied = true
                ProblemLog.shared.log("سجل المشاكل", "نسخ المستخدم السجل من الإعدادات")
            } label: {
                Label(problemLogCopied ? "نُسخ السجل" : "نسخ السجل",
                      systemImage: problemLogCopied ? "checkmark.circle.fill" : "doc.on.doc")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)

            Button { shareItem = ProblemLogShareItem(text: ProblemLog.shared.copyText()) } label: {
                Label("مشاركة السجل", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            Button(role: .destructive) {
                confirmClear = true
            } label: {
                Label("مسح", systemImage: "trash")
            }
            .buttonStyle(.bordered)
            .disabled(problemLog.entries.isEmpty)
        }

        if problemLog.entries.isEmpty {
            Text("لا أحداث مسجلة بعد. ستظهر هنا أحداث الاستيراد والتشغيل والأخطاء.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else {
            Text("آخر \(min(problemLog.entries.count, 50)) حدثاً من \(problemLog.entries.count):")
                .font(.caption.bold())
                .foregroundStyle(.white)
            ForEach(Array(problemLog.entries.suffix(50).reversed())) { entry in
                Text(entry.line)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
        }
    }
    .cardStyle()
    .onAppear { ProblemLog.shared.ensureLoaded() }
    .sheet(item: $shareItem) { item in
        ProblemLogShareView(text: item.text)
    }
    .confirmationDialog("مسح سجل المشاكل؟", isPresented: $confirmClear,
                        titleVisibility: .visible) {
        Button("مسح السجل", role: .destructive) {
            ProblemLog.shared.clear()
            problemLogCopied = false
        }
        Button("إلغاء", role: .cancel) {}
    } message: {
        Text("سيُحذف سجل الأحداث المحلي المنقّح من هذا الجهاز.")
    }
}
}

struct ProblemLogShareItem: Identifiable {
    let id = UUID()
    var text: String
}


/// بطاقة مزامنة iCloud بنية مستقلة مغلفة بـ AnyView في الجذر.
struct CloudSyncSettingsCardView: View {
    @ObservedObject var engine: MatchEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("مزامنة iCloud")
                .font(.headline)
                .foregroundStyle(.white)
            Toggle(isOn: $engine.cloudSyncEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("مزامنة الاشتراكات والإعدادات")
                        .foregroundStyle(.white)
                    Text("الاشتراكات وافتراضيات الصورة/الصوت والقنوات المدمجة والمفضلة والمؤخراً والمحركات وإعدادات المزامنة والأصوات المحفوظة بروابطها بين آيفون وApple TV.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Text(engine.cloudSyncStatus)
                .font(.caption)
                .foregroundStyle(.secondary)
            if let last = engine.cloudLastSyncAt {
                Text("آخر مزامنة: \(last.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button {
                Task { await engine.synchronizeCloudNow(reason: "يدوي") }
            } label: {
                Label(engine.isCloudSyncing ? "جارٍ المزامنة…" : "مزامنة الآن",
                      systemImage: "arrow.triangle.2.circlepath.icloud")
            }
            .buttonStyle(.bordered)
            .disabled(!engine.cloudSyncEnabled || engine.isCloudSyncing)
            Text("كلمات مرور الاشتراكات وتوكن الصوتيات لا تُحفظ في بيانات iCloud هذه؛ مكانها iCloud Keychain فقط. المزامنة تحتاج قدرة iCloud في App ID وملف تهيئة التوقيع؛ إن غابت يعمل التطبيق محلياً وتعرض الحالة السبب دون توقف.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .cardStyle()
    }
}
