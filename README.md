<div align="center">

<img src="Assets.xcassets/AppIcon.appiconset/icon-1024.png" width="140" alt="Sawtna icon">

# صوتنا · Sawtna

**صوت عربي مدبلج فوق فيلمك الأجنبي، من ملف ترجمته.**

Arabic voice-over dubbing for foreign movies and series, driven by their subtitle file.

</div>

---

## العربية

### الفكرة

«صوتنا» تطبيق iPhone يحوّل ترجمة الفيلم أو المسلسل الأجنبي إلى صوت عربي يُنطق في وقته فوق المشهد، مع خفض صوت الفيلم الأصلي إلى خلفية خفيفة. بدل قراءة الترجمة بسرعة، تسمع الحوار بالعربية كأن الفيلم مدبلج.

### كيف يعمل؟

النسخة الأولى تعتمد على ملف الترجمة **SRT** لأن توقيته دقيق سطرًا بسطر، بدل التعرف الصوتي الحي على صوت الأفلام المليء بالموسيقى والمؤثرات. التعرف الصوتي التلقائي مرحلة لاحقة.

1. اختر فيديو من ملفاتك (Files) أو الصق رابطًا مباشرًا MP4/HLS.
2. اختر ملف ترجمة SRT، أو الصق نصه، أو جرّب النص التجريبي المدمج.
3. إن كانت الترجمة إنجليزية، اضغط «ترجم الأسطر» فيترجمها التطبيق للعربية **على الجهاز** بإطار Apple Translation، مع شريط تقدم وإمكانية إيقاف واستكمال.
4. اضغط «توليد الصوت العربي» فيولّد التطبيق صوت كل سطر مسبقًا بصوت Piper العربي على الجهاز ويحفظه، مع تقدم وإيقاف واستكمال.
5. شغّل الفيديو: يُشغَّل صوت كل سطر في وقته، وينخفض صوت الفيلم أثناء النطق، ويظهر السطر الحالي أسفل المشغّل أيضًا.

### المميزات

- مشغّل فيديو مع تقديم/ترجيع ١٠ ثوانٍ وشريط تقدم قابل للسحب وسرعات تشغيل.
- محلّل SRT متين: ترقيم اختياري، أسطر متعددة، إزالة وسوم HTML، ودعم ترميز Windows-1256 للملفات العربية القديمة.
- ترجمة إنجليزي ← عربي على الجهاز، أو نطق الترجمة العربية مباشرة.
- مزامنة دقيقة: إيقاف الفيلم يوقف الصوت، والتقديم يعيد المزامنة، وتداخل الأسطر لا يراكم التأخير.
- صوت عربي Piper على الجهاز (نموذج ar_JO-kareem-low عبر sherpa-onnx) يعمل دون إنترنت بعد التثبيت، مع توليد مسبق لكل الأسطر وتخزينها حتى لا يُعاد توليدها، وصوت النظام احتياطيًا لأي سطر غير مولّد.
- إعدادات: محرك الصوت (Piper أو النظام)، مستوى صوت الفيلم أثناء الدبلجة، سرعة الصوت العربي وطبقته، إيقاف الصوت مع بقاء الترجمة المرئية، وزر اختبار صوت.
- واجهة عربية RTL داكنة، وكل شيء على الجهاز: لا تُرفع ملفاتك ولا ترجماتك لأي خادم.

### الحدود بصدق

- يلزم ملف SRT في هذه النسخة؛ لا يوجد تعرف صوتي تلقائي بعد.
- الصوت العربي Piper صوت أردني واحد بمعدل 16kHz: أوضح من صوت النظام الافتراضي، لكنه ليس تمثيلًا صوتيًا، وصوت واحد لكل الشخصيات، وقد يخطئ في بعض الكلمات والأسماء.
- أول توليد لفيلم كامل قد يستغرق دقائق على الجهاز ويحدث مرة واحدة، ثم يُحفظ الصوت ويُعاد استخدامه.
- حجم التطبيق أكبر من النسخة الأولى لأن نموذج الصوت مضمّن داخله.
- لا يوجد تطابق شفاه؛ الدبلجة صوتية فوق المشهد.
- ترجمة Apple على الجهاز قد تطلب تنزيل حزمة اللغة العربية مرة واحدة من النظام.
- جودة المزامنة تعتمد على دقة توقيت ملف الترجمة نفسه.

### البناء والتثبيت

المشروع XcodeGen، iOS 18.0+، ويعتمد على حزمة sherpa-onnx الرسمية بإصدار 1.13.8 تحديدًا (إصدارات 2.x أسقطت واجهة espeak-ng التي يحتاجها النموذج العربي). سكربت البناء ينزّل نموذج Piper العربي من إصدارات sherpa-onnx الرسمية وقت البناء ويضمّنه في IPA؛ النموذج غير مخزّن في المستودع:

```bash
brew install xcodegen
bash scripts/build_ipa.sh
```

ينتج `build/Sawtna.ipa` غير موقّع (الإصدار 1.1.0)؛ وقّعه بأداتك المعتادة وثبّته. البناء التلقائي على GitHub Actions في `.github/workflows/build.yml` ويرفع artifact باسم `Sawtna-iOS`.

### التراخيص

مكتبة sherpa-onnx بترخيص Apache-2.0، وبيانات espeak-ng المضمّنة مع النموذج بترخيص GPL-3.0، ونموذج الصوت ar_JO-kareem من مشروع Piper ويخضع لترخيص مصدره الأصلي؛ راجع صفحات المشاريع الأصلية قبل أي توزيع تجاري.

---

## English

### About

**Sawtna** is an iPhone app that turns a foreign movie or series subtitle file into Arabic voice-over dubbing, spoken in time over each scene while the original audio is ducked to a low background. Instead of reading subtitles, you hear the dialogue in Arabic.

### How it works

Version 1 is driven by an **SRT subtitle file** because its per-line timing is exact, unlike live speech recognition over movie audio full of music and effects. Automatic speech recognition is a later phase.

1. Pick a video from Files, or paste a direct MP4/HLS link.
2. Pick an SRT file, paste its text, or try the built-in demo text.
3. If the subtitles are English, tap “Translate lines” and the app translates them to Arabic **on device** with Apple Translation, with progress, cancel, and resume.
4. Tap “Generate Arabic voice” and the app pre-generates every line with the on-device Piper Arabic voice and caches it, with progress, cancel, and resume.
5. Play the video: each line's voice plays at its moment, the movie audio ducks while speaking, and the current line is also shown under the player.

### Features

- Video player with ±10s skip, scrubbable progress, and playback speeds.
- Robust SRT parser: optional numbering, multi-line cues, HTML tag stripping, Windows-1256 fallback for older Arabic files.
- English → Arabic on-device translation, or direct speech for Arabic subtitles.
- Tight sync: pausing stops the voice, seeking re-syncs, overlapping cues never accumulate delay.
- On-device Piper Arabic voice (ar_JO-kareem-low model via sherpa-onnx) that works offline after install, with pre-generation and caching of every line and the system voice as fallback for any line not yet generated.
- Settings for voice engine (Piper or system), duck level, Arabic voice rate and pitch, voice on/off with visual subtitles kept, and a voice test button.
- Arabic RTL dark UI, fully on device: your files and subtitles never leave the phone.

### Honest limits

- An SRT file is required in this version; no automatic speech recognition yet.
- The Piper Arabic voice is a single Jordanian voice at 16 kHz: clearer than the default system voice, but not acting, one voice for all characters, and it may mispronounce some words and names.
- First generation for a full movie may take minutes on device and happens once; the audio is then cached and reused.
- The app is larger than version 1 because the voice model is bundled inside it.
- No lip sync; this is voice-over dubbing.
- Apple on-device translation may ask to download the Arabic language pack once.
- Sync quality depends on the subtitle file's own timing accuracy.

### Build and install

XcodeGen project, iOS 18.0+, depending on the official sherpa-onnx package pinned to exactly 1.13.8 (the 2.x line dropped the espeak-ng interface this Arabic model needs). The build script downloads the Piper Arabic model from the official sherpa-onnx releases at build time and bundles it into the IPA; the model is not stored in the repository:

```bash
brew install xcodegen
bash scripts/build_ipa.sh
```

Produces an unsigned `build/Sawtna.ipa` (version 1.1.0); sign it with your usual tool and install. CI builds on GitHub Actions via `.github/workflows/build.yml` and uploads a `Sawtna-iOS` artifact.

### Licenses

The sherpa-onnx library is Apache-2.0, the bundled espeak-ng data is GPL-3.0, and the ar_JO-kareem voice model comes from the Piper project under its upstream dataset license; check the upstream projects before any commercial distribution.
