import SwiftUI

/// إعدادات Apple TV: مصادر Xtream/M3U، محركا الصورة والصوت،
/// مفاتيح الاتصال، الصوتيات المحفوظة والتوكن، سجل المشاكل،
/// مسح البيانات، وحول التطبيق. نماذج نصية ومفاتيح وأزرار اختيار
/// فقط — بلا منزلقات أو حافظة، بما يناسب ريموت التلفزيون.
/// كل بطاقة بنية مستقلة مغلفة بـ AnyView.
struct TVSettingsView: View {
    @ObservedObject var engine: MatchEngine

    var body: some View {
        TVPageView(
            title: "الإعدادات",
            subtitle: "اشتراكاتك ومحركات التشغيل وصوتياتك المحفوظة، مع مزامنة iCloud اختيارية.",
            content: AnyView(content)
        )
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 28) {
            AnyView(TVSettingsAddSourceCard(engine: engine))
            AnyView(TVSettingsSourcesCard(engine: engine))
            AnyView(TVSettingsEnginesCard(engine: engine))
            AnyView(TVSettingsTogglesCard(engine: engine))
            AnyView(TVSettingsCloudSyncCard(engine: engine))
            AnyView(TVSettingsAudioLibrariesCard(engine: engine))
            AnyView(TVSettingsAudioTokenCard(engine: engine))
            AnyView(TVSettingsProblemLogCard())
            AnyView(TVSettingsDataCard(engine: engine))
            AnyView(TVSettingsAboutCard())
        }
    }
}

// MARK: - إضافة مصدر

struct TVSettingsAddSourceCard: View {
    @ObservedObject var engine: MatchEngine
    @State private var kind: SourceKind = .xtream
    @State private var name = ""
    @State private var host = ""
    @State private var username = ""
    @State private var password = ""
    @State private var playlistURL = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            TVCardTitle(title: "إضافة مصدر قنوات", systemImage: "plus.circle.fill")

            HStack(spacing: 16) {
                ForEach(SourceKind.allCases) { sourceKind in
                    AnyView(TVChoiceButton(
                        title: sourceKind.title,
                        systemImage: sourceKind == .xtream
                            ? "person.badge.key.fill" : "list.bullet.rectangle.fill",
                        isSelected: kind == sourceKind
                    ) {
                        kind = sourceKind
                    })
                }
            }

            tvsField(title: "اسم المصدر (اختياري)",
                     placeholder: "مثال: اشتراكي الأول",
                     text: $name)

            if kind == .xtream {
                AnyView(xtreamFields)
            } else {
                tvsField(title: "رابط قائمة M3U",
                         placeholder: "https://…/playlist.m3u",
                         text: $playlistURL,
                         isLTR: true)
            }

            HStack(spacing: 16) {
                TVChoiceButton(title: "إضافة المصدر وتحميل قنواته",
                               systemImage: "checkmark.circle.fill") {
                    if engine.addSource(name: name, kind: kind, host: host,
                                        username: username, password: password,
                                        playlistURL: playlistURL) {
                        name = ""
                        host = ""
                        username = ""
                        password = ""
                        playlistURL = ""
                    }
                }
            }

            if let message = engine.sourceMessage, !message.isEmpty {
                Text(message)
                    .font(.headline)
                    .foregroundStyle(MoalliqTheme.orange)
            }

            Text("كلمة مرور الاشتراك تُحفظ في Keychain على الجهاز فقط، ولا تظهر في أي قائمة أو سجل.")
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .tvCardStyle()
    }

    private var xtreamFields: some View {
        VStack(alignment: .leading, spacing: 16) {
            tvsField(title: "خادم الاشتراك (Host)",
                     placeholder: "example.com:8080",
                     text: $host,
                     isLTR: true)
            tvsField(title: "اسم المستخدم",
                     placeholder: "username",
                     text: $username,
                     isLTR: true)
            VStack(alignment: .leading, spacing: 10) {
                Text("كلمة المرور")
                    .font(.headline.bold())
                    .foregroundStyle(.secondary)
                SecureField("كلمة المرور", text: $password)
                    .font(.title3)
                    .autocorrectionDisabled()
                    .environment(\.layoutDirection, .leftToRight)
            }
        }
    }
}

/// حقل نصي معنون بخط كبير يناسب التلفزيون.
func tvsField(title: String, placeholder: String,
              text: Binding<String>, isLTR: Bool = false) -> some View {
    VStack(alignment: .leading, spacing: 10) {
        Text(title)
            .font(.headline.bold())
            .foregroundStyle(.secondary)
        TextField(placeholder, text: text)
            .font(.title3)
            .autocorrectionDisabled()
            .environment(\.layoutDirection, isLTR ? .leftToRight : .rightToLeft)
    }
}

// MARK: - قائمة المصادر

struct TVSettingsSourcesCard: View {
    @ObservedObject var engine: MatchEngine
    @State private var sourceToDelete: IPTVSource?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            TVCardTitle(title: "مصادري (\(engine.sources.count))",
                        systemImage: "antenna.radiowaves.left.and.right")

            if engine.sources.isEmpty {
                Text("لا مصادر محفوظة بعد. أضف اشتراك Xtream أو قائمة M3U بالأعلى، ويُفضَّل اشتراكان: واحد للصورة وآخر لصوت التعليق.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(engine.sources) { source in
                    AnyView(sourceRow(source))
                }
            }

            if let message = engine.sourceMessage, !message.isEmpty {
                Text(message)
                    .font(.headline)
                    .foregroundStyle(MoalliqTheme.orange)
            }
        }
        .tvCardStyle()
        .confirmationDialog(
            "حذف المصدر؟",
            isPresented: Binding(
                get: { sourceToDelete != nil },
                set: { if !$0 { sourceToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("حذف «\(sourceToDelete?.name ?? "")»", role: .destructive) {
                if let source = sourceToDelete {
                    engine.deleteSource(source)
                }
                sourceToDelete = nil
            }
            Button("إلغاء", role: .cancel) {
                sourceToDelete = nil
            }
        } message: {
            Text("ستُحذف بيانات هذا المصدر وقنواته المحمّلة من الجهاز، ولن يتأثر اشتراكك عند مزوّد الخدمة.")
        }
    }

    private func sourceRow(_ source: IPTVSource) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(source.name)
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(tvsSourceDetail(source))
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                if let summary = engine.accountSummaryBySource[source.id],
                   !summary.isEmpty {
                    Text(summary)
                        .font(.headline)
                        .foregroundStyle(.green)
                        .lineLimit(2)
                }
            }

            HStack(spacing: 14) {
                TVChoiceButton(title: "تحميل القنوات",
                               systemImage: "arrow.down.circle") {
                    engine.loadChannels(for: source)
                }
                TVChoiceButton(
                    title: "افتراضي للصورة",
                    systemImage: "tv",
                    isSelected: engine.defaultVideoSource?.id == source.id
                ) {
                    engine.setDefaultSource(source.id, kind: .video)
                }
                TVChoiceButton(
                    title: "افتراضي للصوت",
                    systemImage: "speaker.wave.2.fill",
                    isSelected: engine.defaultAudioSource?.id == source.id
                ) {
                    engine.setDefaultSource(source.id, kind: .audio)
                }
                TVChoiceButton(title: "حذف", systemImage: "trash") {
                    sourceToDelete = source
                }
            }
        }
        .padding(18)
        .background(Color.white.opacity(0.05),
                    in: RoundedRectangle(cornerRadius: 16))
    }

    private func tvsSourceDetail(_ source: IPTVSource) -> String {
        var parts = [source.kind.title]
        if let role = engine.sourceRoleText(source) {
            parts.append(role)
        }
        if let count = engine.channelCount(for: source) {
            parts.append("\(count) قناة محمّلة")
        } else {
            parts.append("القنوات غير محمّلة بعد")
        }
        return parts.joined(separator: " · ")
    }
}

// MARK: - محركا التشغيل

struct TVSettingsEnginesCard: View {
    @ObservedObject var engine: MatchEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            TVCardTitle(title: "محركات التشغيل", systemImage: "gearshape.2.fill")

            AnyView(TVEngineChoiceBoxView(
                title: "محرك الصورة",
                systemImage: "tv",
                selected: engine.videoEngineKind
            ) { kind in
                engine.setEngineKind(kind, for: .video)
            })

            AnyView(TVEngineChoiceBoxView(
                title: "محرك الصوت",
                systemImage: "speaker.wave.2.fill",
                selected: engine.audioEngineKind
            ) { kind in
                engine.setEngineKind(kind, for: .audio)
            })

            Text("مشغّل آبل هو الافتراضي. جرّب VLC للطرف الذي يرفضه مشغّل آبل (صوت خام بلا امتداد أو بث MPEG-TS)، ويمكن أن يختلف محرك الصورة عن محرك الصوت.")
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .tvCardStyle()
    }
}

// MARK: - مفاتيح السلوك

struct TVSettingsTogglesCard: View {
    @ObservedObject var engine: MatchEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            TVCardTitle(title: "الاتصال والمزامنة", systemImage: "switch.2")

            AnyView(toggleRow(
                title: "وضع الاتصال الواحد",
                detail: "تحذير قبل فتح بث ثانٍ من اشتراك حدّه اتصال واحد، واقتراح مسار صوت داخلي أو مصدر آخر.",
                isOn: Binding(
                    get: { engine.singleConnectionMode },
                    set: { engine.singleConnectionMode = $0 }
                )
            ))

            AnyView(toggleRow(
                title: "إعادة فحص المزامنة تلقائياً",
                detail: "قياس فرق التوقيت دورياً أثناء المشاهدة وتصحيح الإزاحة إن انحرفت.",
                isOn: Binding(
                    get: { engine.autoRecheckEnabled },
                    set: { engine.autoRecheckEnabled = $0 }
                )
            ))

            AnyView(toggleRow(
                title: "عرض كل البرامج في المباريات",
                detail: "إظهار كل برامج دليل القنوات، لا المباريات الرياضية فقط.",
                isOn: Binding(
                    get: { engine.showAllProgrammes },
                    set: { engine.showAllProgrammes = $0 }
                )
            ))
        }
        .tvCardStyle()
    }

    private func toggleRow(title: String, detail: String,
                           isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
        }
        .tint(MoalliqTheme.pink)
    }
}

// MARK: - الصوتيات المحفوظة

struct TVSettingsAudioLibrariesCard: View {
    @ObservedObject var engine: MatchEngine
    @State private var importLink = ""
    @State private var pastedName = ""
    @State private var pastedText = ""
    @State private var libraryToDelete: AudioFileLibrary?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            TVCardTitle(
                title: "صوتياتي المحفوظة (\(engine.savedAudioVoicesCount) صوتاً في \(engine.audioLibraries.count) مكتبة)",
                systemImage: "waveform.badge.plus"
            )

            if engine.isImportingAudioFile {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("جارٍ استيراد الصوتيات…")
                        .font(.title3)
                        .foregroundStyle(.white)
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("استيراد برابط ملف صوتيات")
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                HStack(spacing: 16) {
                    TextField("https://…", text: $importLink)
                        .font(.title3)
                        .autocorrectionDisabled()
                        .environment(\.layoutDirection, .leftToRight)
                    TVChoiceButton(title: "استيراد الرابط",
                                   systemImage: "arrow.down.circle.fill") {
                        engine.importAudioLink(importLink)
                        importLink = ""
                    }
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("أو لصق محتوى قائمة صوتيات نصياً")
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                tvsField(title: "اسم المكتبة (اختياري)",
                         placeholder: "مثال: تعليقاتي",
                         text: $pastedName)
                TextField("الصق محتوى القائمة هنا…",
                          text: $pastedText, axis: .vertical)
                    .font(.headline)
                    .lineLimit(5...10)
                    .autocorrectionDisabled()
                    .environment(\.layoutDirection, .leftToRight)
                HStack(spacing: 16) {
                    TVChoiceButton(title: "استيراد المحتوى الملصوق",
                                   systemImage: "doc.on.clipboard.fill") {
                        engine.importAudioPlaylistText(pastedText, name: pastedName)
                        pastedText = ""
                        pastedName = ""
                    }
                    TVChoiceButton(title: "حفظ كل المكتبات",
                                   systemImage: "square.and.arrow.down.fill") {
                        engine.saveAllAudioLibraries()
                    }
                }
            }

            if let message = engine.audioFileMessage, !message.isEmpty {
                Text(message)
                    .font(.headline)
                    .foregroundStyle(MoalliqTheme.orange)
            }

            if engine.audioLibraries.isEmpty {
                Text("لا مكتبات محفوظة بعد. الاستيراد يحفظ الأصوات محلياً على الجهاز لتبديل التعليق منها أثناء المشاهدة.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(engine.audioLibraries) { library in
                    AnyView(libraryRow(library))
                }
            }
        }
        .tvCardStyle()
        .confirmationDialog(
            "حذف مكتبة الصوتيات؟",
            isPresented: Binding(
                get: { libraryToDelete != nil },
                set: { if !$0 { libraryToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("حذف «\(libraryToDelete?.name ?? "")»", role: .destructive) {
                if let library = libraryToDelete {
                    engine.deleteAudioLibrary(library)
                }
                libraryToDelete = nil
            }
            Button("إلغاء", role: .cancel) {
                libraryToDelete = nil
            }
        } message: {
            Text("ستُحذف هذه المكتبة وأصواتها المحفوظة من الجهاز.")
        }
    }

    private func libraryRow(_ library: AudioFileLibrary) -> some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(library.name)
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text("\(library.origin.title) · \(library.voices.count) صوتاً")
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            TVChoiceButton(title: "حذف المكتبة", systemImage: "trash") {
                libraryToDelete = library
            }
        }
        .padding(18)
        .background(Color.white.opacity(0.05),
                    in: RoundedRectangle(cornerRadius: 16))
    }
}

// MARK: - توكن الصوتيات

struct TVSettingsAudioTokenCard: View {
    @ObservedObject var engine: MatchEngine
    @State private var token = ""
    @State private var parameterName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            TVCardTitle(title: "توكن الصوتيات الخاص بي",
                        systemImage: "key.fill")

            Text(engine.hasAudioToken
                 ? "التوكن محفوظ: •••••••• (لا يظهر كاملاً أبداً)"
                 : "لا توكن محفوظاً بعد.")
                .font(.title3)
                .foregroundStyle(engine.hasAudioToken ? .green : .secondary)

            VStack(alignment: .leading, spacing: 10) {
                Text(engine.hasAudioToken ? "استبدال التوكن" : "التوكن")
                    .font(.headline.bold())
                    .foregroundStyle(.secondary)
                SecureField("التوكن الخاص بك", text: $token)
                    .font(.title3)
                    .autocorrectionDisabled()
                    .environment(\.layoutDirection, .leftToRight)
            }

            tvsField(title: "اسم معامل التوكن في الرابط",
                     placeholder: "token",
                     text: $parameterName,
                     isLTR: true)

            HStack(spacing: 16) {
                TVChoiceButton(title: "حفظ التوكن",
                               systemImage: "lock.fill") {
                    if !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        engine.saveAudioToken(token)
                        token = ""
                    }
                }
                TVChoiceButton(title: "حفظ اسم المعامل",
                               systemImage: "textformat") {
                    engine.setAudioTokenParameterName(parameterName)
                }
                if engine.hasAudioToken {
                    TVChoiceButton(title: "حذف التوكن", systemImage: "trash") {
                        engine.deleteAudioToken()
                        token = ""
                    }
                }
            }

            Text("التوكن يُحفظ في Keychain ويُضاف لروابط أصواتك وقت التشغيل فقط؛ لا يُكتب في القوائم المحفوظة ولا في سجل المشاكل.")
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .tvCardStyle()
        .onAppear {
            if parameterName.isEmpty {
                parameterName = engine.audioTokenParameterName
            }
        }
    }
}

// MARK: - سجل المشاكل

struct TVSettingsProblemLogCard: View {
    @ObservedObject private var problemLog = ProblemLog.shared
    @State private var confirmClear = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            TVCardTitle(title: "سجل المشاكل", systemImage: "list.clipboard.fill")

            Text("آخر الأحداث المنقّحة محلياً (بلا كلمات مرور أو توكنات أو روابط كاملة)، لتشخيص أي عطل.")
                .font(.headline)
                .foregroundStyle(.secondary)

            if problemLog.entries.isEmpty {
                Text("السجل فارغ.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(problemLog.entries.suffix(30).reversed())) { entry in
                        Text(entry.line)
                            .font(.system(.callout, design: .monospaced))
                            .foregroundStyle(.white)
                            .lineLimit(3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(18)
                .background(Color.black.opacity(0.35),
                            in: RoundedRectangle(cornerRadius: 16))
            }

            HStack(spacing: 16) {
                TVChoiceButton(title: "مسح السجل", systemImage: "trash") {
                    confirmClear = true
                }
            }
        }
        .tvCardStyle()
        .onAppear {
            problemLog.ensureLoaded()
        }
        .confirmationDialog(
            "مسح سجل المشاكل؟",
            isPresented: $confirmClear,
            titleVisibility: .visible
        ) {
            Button("مسح السجل", role: .destructive) {
                problemLog.clear()
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("ستُحذف كل أحداث السجل المحفوظة على الجهاز.")
        }
    }
}

// MARK: - مسح البيانات

struct TVSettingsDataCard: View {
    @ObservedObject var engine: MatchEngine

    private enum ClearAction: Equatable {
        case recents
        case favoritesAndRecents
        case merged
    }

    @State private var pendingClear: ClearAction?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            TVCardTitle(title: "البيانات المحلية", systemImage: "internaldrive.fill")

            Text("مسح انتقائي لما حفظه التطبيق على الجهاز؛ الاشتراكات والمكتبات الصوتية لا تُمس هنا.")
                .font(.headline)
                .foregroundStyle(.secondary)

            HStack(spacing: 16) {
                TVChoiceButton(title: "مسح آخر الروابط",
                               systemImage: "clock.arrow.circlepath") {
                    pendingClear = .recents
                }
                TVChoiceButton(title: "مسح المفضلة والمؤخراً",
                               systemImage: "star.slash.fill") {
                    pendingClear = .favoritesAndRecents
                }
                TVChoiceButton(title: "مسح القنوات المدمجة",
                               systemImage: "rectangle.stack.badge.minus") {
                    pendingClear = .merged
                }
            }
        }
        .tvCardStyle()
        .confirmationDialog(
            confirmTitle,
            isPresented: Binding(
                get: { pendingClear != nil },
                set: { if !$0 { pendingClear = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("مسح نهائياً", role: .destructive) {
                performClear()
                pendingClear = nil
            }
            Button("إلغاء", role: .cancel) {
                pendingClear = nil
            }
        } message: {
            Text(confirmMessage)
        }
    }

    private var confirmTitle: String {
        switch pendingClear {
        case .recents: return "مسح آخر الروابط؟"
        case .favoritesAndRecents: return "مسح المفضلة والمؤخراً؟"
        case .merged: return "مسح القنوات المدمجة؟"
        case nil: return "تأكيد المسح"
        }
    }

    private var confirmMessage: String {
        switch pendingClear {
        case .recents:
            return "ستُحذف روابط الصورة والصوت المباشرة المحفوظة مؤخراً."
        case .favoritesAndRecents:
            return "ستُحذف القنوات المفضلة وقائمة القنوات الحديثة."
        case .merged:
            return "ستُحذف كل القنوات المدمجة المحفوظة وإعدادات مزامنتها."
        case nil:
            return ""
        }
    }

    private func performClear() {
        switch pendingClear {
        case .recents:
            engine.clearAllRecents()
        case .favoritesAndRecents:
            engine.clearFavoritesAndRecents()
        case .merged:
            engine.deleteAllSetups()
        case nil:
            break
        }
    }
}

// MARK: - حول التطبيق

struct TVSettingsAboutCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TVCardTitle(title: "حول «معلّق»", systemImage: "info.circle.fill")

            Text("معلّق يجمع صورة قناة أجنبية من اشتراكك مع صوت تعليق عربي من اشتراك آخر أو مكتبة صوتياتك، مع مزامنة يدوية وتلقائية. لا قنوات مدمجة في التطبيق؛ كل المحتوى من مصادرك أنت.")
                .font(.title3)
                .foregroundStyle(.secondary)

            Text("الإصدار \(versionText)")
                .font(.headline.bold())
                .foregroundStyle(.white)
                .environment(\.layoutDirection, .leftToRight)
        }
        .tvCardStyle()
    }

    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        return "\(version) (\(build))"
    }
}

// MARK: - مزامنة iCloud

struct TVSettingsCloudSyncCard: View {
    @ObservedObject var engine: MatchEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            TVCardTitle(title: "مزامنة iCloud",
                        systemImage: "arrow.triangle.2.circlepath.icloud")
            Toggle(isOn: Binding(
                get: { engine.cloudSyncEnabled },
                set: { engine.cloudSyncEnabled = $0 }
            )) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("مزامنة الاشتراكات والإعدادات")
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                    Text("الاشتراكات وافتراضيات الصورة/الصوت والقنوات المدمجة والمفضلة والمؤخراً والمحركات وإعدادات المزامنة والأصوات المحفوظة بروابطها بين Apple TV وآيفون.")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
            }
            .tint(MoalliqTheme.pink)
            Text(engine.cloudSyncStatus)
                .font(.headline)
                .foregroundStyle(.secondary)
            if let last = engine.cloudLastSyncAt {
                Text("آخر مزامنة: \(last.formatted(date: .abbreviated, time: .shortened))")
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
            Button {
                Task { await engine.synchronizeCloudNow(reason: "يدوي") }
            } label: {
                Label(engine.isCloudSyncing ? "جارٍ المزامنة…" : "مزامنة الآن",
                      systemImage: "arrow.triangle.2.circlepath.icloud")
            }
            .disabled(!engine.cloudSyncEnabled || engine.isCloudSyncing)
            Text("كلمات مرور الاشتراكات وتوكن الصوتيات عبر iCloud Keychain فقط، لا في بيانات المزامنة. تحتاج المزامنة قدرة iCloud في App ID وملف تهيئة التوقيع؛ إن غابت يعمل التطبيق محلياً وتعرض الحالة السبب.")
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .tvCardStyle()
    }
}
