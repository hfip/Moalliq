# معلّق Moalliq — Android

نسخة أندرويد من **معلّق**: صورة قناة أجنبية من اشتراكك مع تعليق عربي من
مصدر آخر، بقاعدة كود واحدة لأندرويد موبايل وAndroid TV تتكيف مع اللمس
والريموت. لا قنوات مدمجة؛ كل المصادر والروابط يدخلها المستخدم.

## المزايا

- عربي RTL وخمسة أقسام: مباريات اليوم (EPG)، القنوات، المشغّل، المدمجة، الإعدادات.
- مصادر Xtream/M3U متعددة، بحث بالاسم أو رقم القناة، فئات، فلتر رياضية،
  مفضلة ومؤخراً.
- الصورة تشتغل مباشرة عند اختيار القناة، دون زر تشغيل.
- تبديل الصوت بخطوتين: اشتراكات أولاً ثم قنوات للصوت فقط ببحث الاسم/الرقم،
  إضافة إلى صوتيات محفوظة من ملف M3U أو رابط، وتوكن خاص مشفر.
- خانة «محرك الصورة» بخيارين وخانة «محرك الصوت» بخيارين:
  مشغّل أندرويد (ExoPlayer/Media3) أو VLC (libVLC)، لكل طرف مستقلاً.
- مزامنة يدوية ±120 ثانية، ومزامنة تلقائية من حافة HLS
  (`EXT-X-PROGRAM-DATE-TIME`) حيث تنطبق، مع إعادة فحص اختيارية كل دقيقة.
- حماية اتصال واحد: تحذير قبل فتح صوت من نفس اشتراك الصورة إن كان
  `max_connections=1`، ومسار صوت عربي داخلي إن توفر.
- كلمات المرور والتوكن مشفرة بمفتاح AES-GCM داخل Android Keystore،
  ولا تدخل التخزين العادي ولا سجل المشاكل ولا ملف المزامنة.
- سجل مشاكل منقّح قابل للنسخ (مضيف فقط، بلا روابط كاملة ولا أسرار).
- Android TV: واجهة تركيز ريموت واضحة، قائمة جانبية، وLeanback launcher
  مع بانر تلفزيوني، في نفس APK الموبايل.

## مزامنة البيانات

iCloud غير متاح على أندرويد، فالمزامنة هنا بملف تصدير/استيراد من
الإعدادات: الاشتراكات والمفضلة والمدمجة والأصوات المحفوظة والإعدادات.
كلمات المرور والتوكن لا تُصدَّر أبداً وتُدخل مجدداً على الجهاز الآخر.

## البناء

يتطلب JDK 17 وGradle 8.11.1 وAndroid SDK 36 للتجميع
(AGP 8.10.0 وKotlin 2.2.10؛ `targetSdk` يبقى 35):

```bash
cd android
gradle :app:assembleDebug :app:assembleRelease
```

البناء مقسّم حسب المعمارية (ABI splits) بدل APK شامل ثقيل بسبب مكتبات
VLC الأصلية، وكل ملف أقل من 100MB:

- `app-arm64-v8a-debug.apk`: قابل للتثبيت مباشرة، لمعظم الموبايلات
  وأجهزة Android TV الحديثة.
- `app-armeabi-v7a-debug.apk`: قابل للتثبيت مباشرة، لأجهزة التلفزيون
  الأقدم 32-bit.
- `app-arm64-v8a-release-unsigned.apk` و
  `app-armeabi-v7a-release-unsigned.apk`: غير موقّعة؛ وقّعها بمفتاحك
  قبل النشر. لا مفاتيح توقيع حقيقية في المشروع.

GitHub Actions: انسخ `workflow/build-android.yml` إلى
`.github/workflows/build-android.yml` في جذر المستودع؛ يبني الملفات
الأربعة، يتحقق أن كل ملف أقل من 100MB، ويرفعها كآثار منفصلة.

## ملاحظات

- الحد الأدنى Android 8.0 (API 26)، الهدف API 35.
- البث الصافي HTTP مسموح لأن اشتراكات IPTV للمستخدم غالباً HTTP.
- VLC عبر libVLC خاضع لرخصة LGPL؛ مصدر التطبيق متاح في هذا المستودع.

---

# Moalliq — Android

Android version of **Moalliq**: a foreign channel picture from your own
subscription with Arabic commentary audio from another source. One codebase
for Android phones and Android TV, adapting to touch and remote. No bundled
channels; every source and link is user-supplied.

## Features

- Arabic RTL, five sections: today's matches (EPG), channels, player,
  merged channels, settings.
- Multiple Xtream/M3U sources, search by name or channel number, categories,
  sports filter, favorites and recents.
- Picture plays immediately on selection, no play button needed.
- Two-step audio switching: subscriptions first, then audio-only channels
  searchable by name/number, plus saved voices from an M3U file or link and
  an encrypted personal token.
- Separate two-option choice boxes for picture engine and audio engine:
  Android player (ExoPlayer/Media3) or VLC (libVLC), independently per side.
- Manual ±120s sync and automatic sync from the HLS live edge
  (`EXT-X-PROGRAM-DATE-TIME`) where applicable, optional 60s recheck.
- Single-connection protection: warning before opening audio from the same
  subscription when `max_connections=1`, plus internal Arabic audio track.
- Passwords and token encrypted with an AES-GCM key in Android Keystore;
  never in plain storage, the problem log, or the sync file.
- Redacted copyable problem log (host only, no full URLs or secrets).
- Android TV: clear remote focus, side rail, Leanback launcher and TV
  banner, in the same APK as phones.

## Data sync

iCloud is not available on Android, so sync uses an export/import file in
Settings: subscriptions, favorites, merged channels, saved voices and
settings. Passwords and the token are never exported and must be re-entered
on the other device.

## Build

Requires JDK 17, Gradle 8.11.1 and Android SDK 36 to compile
(AGP 8.10.0 and Kotlin 2.2.10; `targetSdk` remains 35):

```bash
cd android
gradle :app:assembleDebug :app:assembleRelease
```

Builds are split per ABI instead of one heavy universal APK (because of
VLC's native libraries), and each file is under 100 MB:

- `app-arm64-v8a-debug.apk`: directly installable, for most phones and
  modern Android TV devices.
- `app-armeabi-v7a-debug.apk`: directly installable, for older 32-bit TVs.
- `app-arm64-v8a-release-unsigned.apk` and
  `app-armeabi-v7a-release-unsigned.apk`: unsigned; sign with your own key
  before publishing. No real signing keys are committed.

GitHub Actions: copy `workflow/build-android.yml` to
`.github/workflows/build-android.yml` at the repository root; it builds all
four files, verifies each is under 100 MB, and uploads them as separate
artifacts.

## Notes

- Minimum Android 8.0 (API 26), target API 35.
- Cleartext HTTP is allowed because user IPTV subscriptions are often HTTP.
- VLC via libVLC is LGPL; the app source is available in this repository.
