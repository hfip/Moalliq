import SwiftUI

/// القنوات المدمجة في Apple TV: قائمة المحفوظة (تطبيق ثم انتقال
/// للمشغّل، وحذف بتأكيد)، وحفظ الاختيار الحالي باسم وتأخير بدء
/// الصورة والصوت بالملي ثانية بأزرار ‎±100‎ تناسب الريموت.
struct TVMergedView: View {
    @ObservedObject var engine: MatchEngine
    let onOpenPlayer: () -> Void

    @State private var name = ""
    @State private var videoDelayMs = 0
    @State private var audioDelayMs = 0
    @State private var videoURLText = ""
    @State private var audioURLText = ""
    @State private var setupToDelete: MatchSetup?

    var body: some View {
        TVPageView(
            title: "القنوات المدمجة",
            subtitle: "قناة صورة + صوت تعليق + تأخير كل منهما وإزاحة المزامنة، بضغطة واحدة.",
            content: AnyView(content)
        )
        .confirmationDialog(
            "حذف القناة المدمجة؟",
            isPresented: Binding(
                get: { setupToDelete != nil },
                set: { if !$0 { setupToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("حذف «\(setupToDelete?.name ?? "")»", role: .destructive) {
                if let setup = setupToDelete {
                    engine.deleteSetup(setup)
                }
                setupToDelete = nil
            }
            Button("إلغاء", role: .cancel) {
                setupToDelete = nil
            }
        } message: {
            Text("سيُحذف هذا الإعداد المحفوظ فقط، ولن تتأثر اشتراكاتك أو قنواتك.")
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 28) {
            AnyView(TVSelectionSummaryView(engine: engine))
            AnyView(savedListCard)
            AnyView(saveCurrentCard)
        }
    }

    // MARK: - القائمة المحفوظة

    private var savedListCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            TVCardTitle(title: "المحفوظة (\(engine.setups.count))",
                        systemImage: "rectangle.stack.fill")

            if engine.setups.isEmpty {
                Text("لا قنوات مدمجة محفوظة بعد. اختر صورة وصوتاً واضبط المزامنة، ثم احفظ الاختيار الحالي بالأسفل.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(engine.setups) { setup in
                    AnyView(setupRow(setup))
                }
            }
        }
        .tvCardStyle()
    }

    private func setupRow(_ setup: MatchSetup) -> some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(setup.name)
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(tvmSetupDetail(setup))
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            TVChoiceButton(title: "تشغيل", systemImage: "play.fill") {
                engine.applySetup(setup)
                onOpenPlayer()
            }
            TVChoiceButton(title: "حذف", systemImage: "trash") {
                setupToDelete = setup
            }
        }
        .padding(18)
        .background(Color.white.opacity(0.05),
                    in: RoundedRectangle(cornerRadius: 16))
    }

    private func tvmSetupDetail(_ setup: MatchSetup) -> String {
        let offset = Int(min(max(setup.offsetSeconds.rounded(), -120), 120))
        let offsetText = offset == 0
            ? "مزامنة متطابقة"
            : (offset > 0
               ? "التعليق متأخر \(offset) ثانية"
               : "التعليق متقدم \(-offset) ثانية")
        return "\(offsetText) · تأخير الصورة \(setup.effectiveVideoDelayMs)ms · تأخير الصوت \(setup.effectiveAudioDelayMs)ms"
    }

    // MARK: - حفظ الاختيار الحالي

    private var saveCurrentCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            TVCardTitle(title: "حفظ الاختيار الحالي",
                        systemImage: "plus.rectangle.on.rectangle")

            Text(currentSelectionText)
                .font(.title3)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 12) {
                Text("الاسم (اختياري — يُولَّد من اسمي القناتين إن تُرك فارغاً)")
                    .font(.headline.bold())
                    .foregroundStyle(.secondary)
                TextField("اسم القناة المدمجة", text: $name)
                    .font(.title3)
                    .autocorrectionDisabled()
            }

            AnyView(delayRow(title: "تأخير بدء الصورة",
                             value: $videoDelayMs))
            AnyView(delayRow(title: "تأخير بدء الصوت",
                             value: $audioDelayMs))

            Text("التأخير بالملي ثانية وبخطوات 100، يُطبَّق عند بدء التشغيل والمزامنة إضافة إلى إزاحة المزامنة بالثواني الحالية (\(tvmSignedOffset) ثانية).")
                .font(.headline)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 12) {
                Text("روابط مباشرة (اختيارية — فقط إن كان اختيارك الحالي برابط لا من اشتراك)")
                    .font(.headline.bold())
                    .foregroundStyle(.secondary)
                TextField("رابط الصورة المباشر https://…", text: $videoURLText)
                    .font(.title3)
                    .autocorrectionDisabled()
                    .environment(\.layoutDirection, .leftToRight)
                TextField("رابط الصوت المباشر https://…", text: $audioURLText)
                    .font(.title3)
                    .autocorrectionDisabled()
                    .environment(\.layoutDirection, .leftToRight)
            }

            HStack(spacing: 16) {
                TVChoiceButton(title: "حفظ القناة المدمجة",
                               systemImage: "square.and.arrow.down.fill") {
                    if engine.saveMergedChannel(
                        name: name,
                        videoURL: videoURLText,
                        audioURL: audioURLText,
                        videoDelayMs: videoDelayMs,
                        audioDelayMs: audioDelayMs
                    ) {
                        name = ""
                        videoURLText = ""
                        audioURLText = ""
                    }
                }
            }

            if let message = engine.statusMessage, !message.isEmpty {
                Text(message)
                    .font(.headline)
                    .foregroundStyle(MoalliqTheme.orange)
            }
        }
        .tvCardStyle()
    }

    private var currentSelectionText: String {
        let video = engine.videoName.isEmpty ? "لم تُختر صورة بعد" : engine.videoName
        let audio = engine.useInternalAudio
            ? "مسار صوت داخلي (اتصال واحد)"
            : (engine.audioName.isEmpty ? "لم يُختر صوت بعد" : engine.audioName)
        return "الصورة: \(video) · الصوت: \(audio)"
    }

    private var tvmSignedOffset: String {
        let value = Int(min(max(engine.targetOffset.rounded(), -120), 120))
        return value > 0 ? "+\(value)" : "\(value)"
    }

    private func delayRow(title: String, value: Binding<Int>) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                Text("\(value.wrappedValue) ملي ثانية")
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            TVChoiceButton(title: "-100", systemImage: "minus") {
                value.wrappedValue = max(value.wrappedValue - 100, 0)
            }
            TVChoiceButton(title: "تصفير", systemImage: "arrow.counterclockwise") {
                value.wrappedValue = 0
            }
            TVChoiceButton(title: "+100", systemImage: "plus") {
                value.wrappedValue = min(value.wrappedValue + 100, 120_000)
            }
        }
        .padding(18)
        .background(Color.white.opacity(0.05),
                    in: RoundedRectangle(cornerRadius: 16))
    }
}
