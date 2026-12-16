<div align="center">

<img src="Assets.xcassets/AppIcon.appiconset/icon-1024.png" width="140" alt="Moalliq icon">

# معلّق · Moalliq

**شاهد المباراة بصورة القناة وصوت المعلّق العربي، متزامنين.**

**Watch the match with the channel's picture and Arabic commentary audio, in sync.**

الإصدار 2.0.0 · آيفون · iOS 18 فأحدث

</div>

---

## العربية

### ما هو «معلّق»؟

«معلّق» مشغّل مباريات للآيفون يزامن قناة فيديو مباشرة (m3u8) مع صوت تعليق عربي منفصل. تشاهد صورة القناة، وتكتم صوتها الأصلي، وتسمع المعلّق العربي من رابط صوت مستقل، مع ضبط التأخير بالموجب والسالب حتى يتطابق التعليق مع الصورة.

> كان اسم التطبيق سابقاً «صوتنا» (Sawtna)، وحُذف وضع الأفلام نهائياً في الإصدار 2.0.0 ليصبح التطبيق للمباريات فقط.

**لا يحتوي التطبيق أي قنوات أو روابط مدمجة.** كل الروابط والقوائم يدخلها المستخدم بنفسه من مصادره الخاصة.

### المزايا

- مشغّلان مستقلان: قناة فيديو مباشرة وصوت تعليق عربي منفصل، لكل منهما حالة تحميل وخطأ واضحة بالعربية.
- صوت القناة الأصلي مكتوم افتراضياً، مع منزلق لرفعه إن أردت أجواء الملعب بخلفية خفيفة، ومنزلق مستقل لصوت التعليق.
- ضبط إزاحة المزامنة من ‎-120‎ إلى ‎+120‎ ثانية: أزرار ‎-10/-1/+1/+10‎ ومنزلق وعرض رقمي ووصف واضح (الصوت متأخر/متقدم) وزر تصفير، مع عدّاد ظاهر أثناء تطبيق الفرق.
- زر «مزامنة من البث المباشر» يعيد الفيديو والصوت إلى الحافة الحية ويطبّق الإزاحة من جديد.
- إدخال رابط فيديو ورابط صوت مباشرين، مع لصق من الحافظة وتشغيل بضغطة لكل منهما.
- تحميل قائمة M3U برابطها (قنوات فيديو أو قنوات صوت) مع بحث واختيار قناة تملأ الحقل المناسب وتشغّلها، وحد أقصى لحجم القائمة ومهلة ورسائل خطأ عربية.
- آخر 10 روابط محفوظة للفيديو وآخر 10 للصوت، مع حذف فردي ومسح الكل.
- حفظ «إعداد مباراة» باسم يضم رابطي الفيديو والصوت وإزاحة المزامنة، واستعادته بضغطة واحدة. كل الحفظ محلي على الجهاز فقط.
- واجهة عربية RTL داكنة.

### طريقة الاستخدام

1. ضع رابط قناة الفيديو المباشر (m3u8) في بطاقة «قناة الفيديو»، أو حمّله من قائمة M3U خاصة بك.
2. ضع رابط صوت التعليق العربي في بطاقة «صوت التعليق العربي»، أو اختره من قائمة صوتية.
3. اضغط «تشغيل المباراة». يبدأ الطرفان من الحافة الحية، وصوت القناة الأصلي مكتوم.
4. إن سبق التعليقُ الصورة فاضغط ‎+‎ لتأخير الصوت، وإن تأخر عنها فاضغط ‎-‎ لتقديمه، حتى يتطابقا. جرّب ثانية واحدة كل مرة أولاً.
5. قبل مباراة متكررة، احفظ الإعداد باسم من بطاقة «إعدادات مباريات محفوظة» لاستعادته بضغطة.

### حدود المزامنة في البث الحي — بصدق

- البث المباشر لا يقبل القفز الزمني الموثوق، لذا تتم المزامنة بإيقاف أحد الطرفين مؤقتاً مدة الفرق: تأخير الصوت يوقف الصوت بينما تستمر الصورة، وتقديمه يوقف الصورة بينما يستمر الصوت. سترى عدّاد الانتظار أثناء ذلك.
- الإيقاف المؤقت للمباراة يفسد الإزاحة، لأن البث الحي يستمر؛ عند التشغيل من جديد يزامن التطبيق من الحافة الحية ويطبّق إزاحتك المحفوظة.
- قد تنحرف المزامنة ببطء مع طول المباراة بسبب اختلاف تأخير كل بث عن الآخر؛ صحّحها بضغطة ‎+1‎ أو ‎-1‎ عند الحاجة.
- جودة الصورة والصوت وثباتهما يعتمدان على مصدرَي البث اللذين تدخلهما، وعلى اتصالك. الروابط التي تحتاج تسجيل دخول أو كوكيز غالباً لا تعمل.
- الصيغ المدعومة هي ما يدعمه مشغّل iOS الأصلي، وفي مقدمتها HLS ‏(m3u8).

### البناء والتوقيع

لا يوجد Xcode في بيئة التطوير الحالية، فالتحقق يتم عبر GitHub Actions:

```bash
bash scripts/build_ipa.sh
```

ينتج ملف IPA غير موقّع في `build/Sawtna.ipa`، توقّعه بشهادتك الخاصة ثم تثبّته. معرّف الحزمة `com.sawtna.app` كما هو، حتى تُثبَّت النسخة 2.0.0 فوق النسخة القديمة. يتطلب iOS 18 فأحدث، ولا توجد أي مكتبات خارجية.

---

## English

### What is Moalliq?

Moalliq is an iPhone match player that syncs a live video channel (m3u8) with a separate Arabic commentary audio stream. You watch the channel's picture, mute its original sound, and hear the Arabic commentator from an independent audio link, adjusting the delay in either direction until commentary and picture line up.

> The app was previously named Sawtna (صوتنا); the movies mode was removed entirely in version 2.0.0, making it a matches-only app.

**The app contains no bundled channels or links.** Every link and playlist is entered by the user from their own sources.

### Features

- Two independent players — live video channel and Arabic commentary audio — each with clear Arabic loading/error states.
- Original channel sound muted by default, with a slider to raise it for stadium ambience, plus an independent commentary volume slider.
- Sync offset from -120 to +120 seconds: -10/-1/+1/+10 buttons, a slider, a numeric readout with a plain-language description (audio behind/ahead), a reset button, and a visible countdown while the offset is applied.
- "Sync from live" returns both streams to the live edge and reapplies the offset.
- Direct video and audio link entry, each with paste-from-clipboard and play in one tap.
- Load an M3U playlist by URL (video or audio channels) with search; picking a channel fills the matching field and plays it. Playlist size cap, timeout, and Arabic error messages included.
- Last 10 video links and last 10 audio links saved, with per-item delete and clear-all.
- Save a named "match setup" holding both links and the sync offset, restored in one tap. All storage is local to the device.
- Dark Arabic RTL interface.

### How to use

1. Put your live video channel link (m3u8) in the video card, or load it from your own M3U playlist.
2. Put the Arabic commentary audio link in the commentary card, or pick it from an audio playlist.
3. Tap "تشغيل المباراة" (Play match). Both streams start at the live edge with the original sound muted.
4. If commentary is ahead of the picture, tap + to delay the audio; if it is behind, tap - to advance it, until they match. Start with one second at a time.
5. For a recurring match, save the setup by name to restore it in one tap.

### Live-sync limits — honestly

- Live streams do not support reliable seeking, so sync is achieved by pausing one side for the difference: delaying audio pauses the audio while the picture continues; advancing it pauses the picture while the audio continues. A countdown shows while this happens.
- Pausing the match breaks the offset because the live broadcast moves on; on play, the app resyncs from the live edge and reapplies your saved offset.
- Sync may drift slowly over a long match because each stream has its own latency; correct it with a +1 or -1 tap when needed.
- Picture/audio quality and stability depend on the two stream sources you enter and on your connection. Links requiring login or cookies usually will not work.
- Supported formats are those of the native iOS player, chiefly HLS (m3u8).

### Build and signing

There is no Xcode in the current development environment, so verification runs through GitHub Actions:

```bash
bash scripts/build_ipa.sh
```

This produces an unsigned IPA at `build/Sawtna.ipa`; sign it with your own certificate and install it. The bundle ID remains `com.sawtna.app` so 2.0.0 installs over the old app. Requires iOS 18 or later, with no external dependencies.
