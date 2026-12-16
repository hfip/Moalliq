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
4. شغّل الفيديو: يُنطق كل سطر بالعربية في وقته، وينخفض صوت الفيلم أثناء النطق، ويظهر السطر الحالي أسفل المشغّل أيضًا.

### المميزات

- مشغّل فيديو مع تقديم/ترجيع ١٠ ثوانٍ وشريط تقدم قابل للسحب وسرعات تشغيل.
- محلّل SRT متين: ترقيم اختياري، أسطر متعددة، إزالة وسوم HTML، ودعم ترميز Windows-1256 للملفات العربية القديمة.
- ترجمة إنجليزي ← عربي على الجهاز، أو نطق الترجمة العربية مباشرة.
- مزامنة دقيقة: إيقاف الفيلم يوقف الصوت، والتقديم يعيد المزامنة، وتداخل الأسطر لا يراكم التأخير.
- إعدادات: مستوى صوت الفيلم أثناء الدبلجة، سرعة الصوت العربي وطبقته، إيقاف الصوت مع بقاء الترجمة المرئية، وزر اختبار صوت.
- واجهة عربية RTL داكنة، وكل شيء على الجهاز: لا تُرفع ملفاتك ولا ترجماتك لأي خادم.

### الحدود بصدق

- يلزم ملف SRT في هذه النسخة؛ لا يوجد تعرف صوتي تلقائي بعد.
- الصوت العربي هو صوت نظام iOS، جودته جيدة لكنه ليس تمثيلًا صوتيًا، وصوت واحد لكل الشخصيات.
- لا يوجد تطابق شفاه؛ الدبلجة صوتية فوق المشهد.
- ترجمة Apple على الجهاز قد تطلب تنزيل حزمة اللغة العربية مرة واحدة من النظام.
- جودة المزامنة تعتمد على دقة توقيت ملف الترجمة نفسه.

### البناء والتثبيت

المشروع XcodeGen بدون مكتبات خارجية، iOS 17.4+:

```bash
brew install xcodegen
bash scripts/build_ipa.sh
```

ينتج `build/Sawtna.ipa` غير موقّع؛ وقّعه بأداتك المعتادة وثبّته. البناء التلقائي على GitHub Actions في `.github/workflows/build.yml` ويرفع artifact باسم `Sawtna-iOS`.

---

## English

### About

**Sawtna** is an iPhone app that turns a foreign movie or series subtitle file into Arabic voice-over dubbing, spoken in time over each scene while the original audio is ducked to a low background. Instead of reading subtitles, you hear the dialogue in Arabic.

### How it works

Version 1 is driven by an **SRT subtitle file** because its per-line timing is exact, unlike live speech recognition over movie audio full of music and effects. Automatic speech recognition is a later phase.

1. Pick a video from Files, or paste a direct MP4/HLS link.
2. Pick an SRT file, paste its text, or try the built-in demo text.
3. If the subtitles are English, tap “Translate lines” and the app translates them to Arabic **on device** with Apple Translation, with progress, cancel, and resume.
4. Play the video: each line is spoken in Arabic at its moment, the movie audio ducks while speaking, and the current line is also shown under the player.

### Features

- Video player with ±10s skip, scrubbable progress, and playback speeds.
- Robust SRT parser: optional numbering, multi-line cues, HTML tag stripping, Windows-1256 fallback for older Arabic files.
- English → Arabic on-device translation, or direct speech for Arabic subtitles.
- Tight sync: pausing stops the voice, seeking re-syncs, overlapping cues never accumulate delay.
- Settings for duck level, Arabic voice rate and pitch, voice on/off with visual subtitles kept, and a voice test button.
- Arabic RTL dark UI, fully on device: your files and subtitles never leave the phone.

### Honest limits

- An SRT file is required in this version; no automatic speech recognition yet.
- The Arabic voice is the iOS system voice: clear, but not acting, and one voice for all characters.
- No lip sync; this is voice-over dubbing.
- Apple on-device translation may ask to download the Arabic language pack once.
- Sync quality depends on the subtitle file's own timing accuracy.

### Build and install

XcodeGen project, no external dependencies, iOS 17.4+:

```bash
brew install xcodegen
bash scripts/build_ipa.sh
```

Produces an unsigned `build/Sawtna.ipa`; sign it with your usual tool and install. CI builds on GitHub Actions via `.github/workflows/build.yml` and uploads a `Sawtna-iOS` artifact.
